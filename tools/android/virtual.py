#!/usr/bin/env python3
"""AND-01 / AND-03. Exercise one signed preview on a disposable Android Emulator."""
from __future__ import annotations

import argparse
import io
import json
import math
import os
from pathlib import Path
import re
import secrets
import shlex
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.android.install_preview import install
from tools.android.preview import PACKAGE, require


def check_device(props, api, page_size, abi="arm64-v8a"):
    require(props.get("ro.kernel.qemu") == "1" or props.get("ro.boot.qemu") == "1",
            "refusing a non-emulator device")
    require(props.get("ro.build.version.sdk") == str(api), "wrong Android API")
    require(props.get("sys.boot_completed") == "1", "emulator has not booted")
    abis = props.get("ro.product.cpu.abilist", "").split(",")
    require(abi in abis, f"image cannot install {abi}")
    if abi == "x86_64":
        require(abis[0] == abi, "expected an x86_64 emulator")
    elif abis[0] != "arm64-v8a":
        require(abis[0] == "x86_64" and props.get("ro.dalvik.vm.native.bridge") not in ("", "0", None),
                "no ARM64 translation bridge")
    require(int(props["page_size"]) == page_size, "wrong page size")


def check_flight(event, commit):
    require(event.get("commit") == commit and commit and event.get("aircraft") == "jensen-das-ugly-stik-60"
            and event.get("field") == "club_field", "wrong flight identity")
    require(type(event.get("tick")) is int and event["tick"] > 0, "no accepted flight tick")
    require(event.get("backend") == "gdscript_reference" and event.get("renderer") == "gl_compatibility"
            and event.get("driver") in ("opengl3", "opengl3_angle", "opengl3_es"), "unexpected flight backend or driver")


def _contrast(region, trim_percent):
    # Measure the grayscale range after discarding sparse highlights and shadows.
    histogram = region.histogram()

    def tail(bins):
        remaining = region.width * region.height * trim_percent // 100
        for value, count in enumerate(bins):
            remaining -= count
            if remaining < 0:
                return value
        raise ValueError("empty screenshot region")

    return 255 - tail(histogram) - tail(reversed(histogram))


def check_frame(data, size, *, flight=False):
    from PIL import Image
    with Image.open(io.BytesIO(data)) as image:
        require(image.format == "PNG" and image.size == size, f"unexpected screenshot size {image.size}, expected {size}")
        w, h = size
        center = image.crop((w // 4, h // 4, 3 * w // 4, 3 * h // 4)).convert("L")
    require(_contrast(center, 1) >= 6, "blank center of displayed frame")
    if flight:
        # Exclude the top buttons and corner gimbals. One horizon, aircraft
        # silhouette or HUD glyph alone cannot establish a visible landscape.
        w, h = center.size
        rows = 0
        for y in range(3):
            tiles = [center.crop((x * w // 4, y * h // 3, (x + 1) * w // 4, (y + 1) * h // 3))
                     for x in range(4)]
            if sum(_contrast(tile, 5) >= 8 for tile in tiles) >= 3:
                rows += 1
        require(rows >= 2, "blank flight scene outside overlays")


def check_ui(event):
    screen = event.get("screen")
    require(screen in ("home", "settings", "loading", "flight", "pause"), "invalid UI transition")
    if screen in ("flight", "pause"):
        require(type(event["tick"]) is int and event["tick"] >= 0, "invalid simulation tick")
    if screen == "flight":
        require(type(event["contacts"]) is int and 0 <= event["contacts"] <= 2, "invalid contact count")
        for key in ("throttle", "taxi_m"):
            value = event[key]
            require(type(value) in (int, float) and math.isfinite(value) and value >= 0, f"invalid {key}")
        require(event["throttle"] <= 1 and type(event["crossed"]) is bool and type(event["cut_held"]) is bool,
                "invalid stick state")
    for key in ("idle", "full", "cut", "pause", "left", "right", "fly", "resume", "end", "scroll",
                "settings", "interface", "picker", "option1", "option2"):
        if key in event:
            point = event[key]
            require(isinstance(point, list) and len(point) == 2 and all(type(c) is int for c in point),
                    f"invalid point for {key}")


def gesture(event):
    """Synchronize both sticks, cross them, then press Cut while both remain down."""
    def move(point, duration=0):
        return dict(type="pointerMove", x=point[0], y=point[1], duration=duration)

    def pause(ms):
        return dict(type="pause", duration=ms)

    down, up = dict(type="pointerDown", button=0), dict(type="pointerUp", button=0)
    fingers = []
    for side, opposite, mode in (("left", "right", 2), ("right", "left", 1)):
        throttle = event["mode"] == mode
        start = event["idle"] if throttle else event[side]
        crossed = [event[opposite][0], event[side][1]]
        steps = [move(start), down, pause(500), move(crossed, 500), pause(900),
                 pause(100), pause(1100), pause(100), move(event[side], 400), pause(500), up]
        fingers.append((side, steps))
    fingers.append(("cut", [move(event["cut"]), pause(0), pause(500), pause(500), pause(900),
                            down, pause(1100), up, pause(400), pause(500), pause(0)]))
    return [dict(type="pointer", id=name, parameters={"pointerType": "touch"}, actions=steps)
            for name, steps in fingers]


LOG_LINE = re.compile(r"^\d+-\d+\s+\S+\s+(\d+)\s+(\d+)\s+([VDIWEF])\s+([^:]+):\s*(.*)$")
GODOT_ERROR = re.compile(r"\b(?:SCRIPT ERROR|SHADER ERROR|ERROR|FATAL EXCEPTION):")
WARNING_DETAIL = re.compile(r"(?:at: .+|GDScript backtrace \(most recent call first\):|\[\d+\] .+)")


class Journey:
    def __init__(self, args, report):
        self.args, self.report = args, report
        self.adb = [str(Path(os.environ["ANDROID_HOME"]) / "platform-tools/adb"), "-s", args.serial]
        self.pid = None
        self.events = report["events"] = []
        self.cursor = 0
        self.start = time.monotonic()
        self.size = report["pixels"] = (args.width, 1080)
        self.case = 0
        self.warning_threads = {}

    def shell(self, *cmd, timeout=20, optional=False):
        proc = subprocess.run([*self.adb, "shell", *map(str, cmd)], text=True, capture_output=True, timeout=timeout)
        if proc.returncode and not optional:
            raise RuntimeError(f"adb shell {cmd} failed: {proc.stderr or proc.stdout}")
        return proc.stdout.strip()

    def prepare_device(self):
        props = dict(re.findall(r"^\[([^]]+)\]: \[([^]]*)\]$", self.shell("getprop"), re.M))
        info = {name: props.get(name, "") for name in (
            "ro.build.fingerprint", "ro.build.version.sdk", "ro.boot.qemu", "ro.kernel.qemu",
            "sys.boot_completed", "ro.product.cpu.abilist", "ro.dalvik.vm.native.bridge", "ro.hardware.egl")}
        info["page_size"] = self.shell("getconf", "PAGE_SIZE")
        self.report["device"] = info
        check_device(info, self.args.api, self.args.page_size, self.args.abi)
        self.shell("wm", "dismiss-keyguard")
        self.shell("settings", "put", "secure", "immersive_mode_confirmations", "confirmed")
        self.shell("cmd", "connectivity", "airplane-mode", "enable")
        self.shell("svc", "wifi", "disable")
        self.shell("svc", "data", "disable")
        if self.args.page_size == 16384:
            # Android 16's per-system page compatibility switch, on disposable images only.
            for prop, value in (("bionic.linker.16kb.app_compat.enabled", "false"),
                                ("pm.16kb.app_compat.disabled", "true")):
                self.shell("setprop", prop, value)
                require(self.shell("getprop", prop) == value, "could not disable page compatibility")
        self.check_offline()

    def prepare(self):
        self.prepare_device()
        self.report["installation"] = install(self.args.artifact, self.args.commit, self.args.serial,
                                               self.args.mode, self.args.out, abi=self.args.abi)
        self.report["ready_s"] = self.elapsed()
        component = self.shell("cmd", "package", "resolve-activity", "--brief", "-a", "android.intent.action.MAIN",
                               "-c", "android.intent.category.LAUNCHER", PACKAGE).splitlines()[-1]
        require(re.fullmatch(re.escape(PACKAGE) + r"/[A-Za-z0-9_.$]+", component), "cannot resolve preview activity")
        self.component = component
        if self.args.extended:
            import uiautomator2
            self.device = uiautomator2.connect(self.args.serial)

    def check_offline(self):
        deadline = time.monotonic() + 15
        while time.monotonic() < deadline:
            if self.shell("settings", "get", "global", "airplane_mode_on") == "1" and re.search(
                    r"Active default network:\s*(none|null)\b", self.shell("dumpsys", "connectivity"), re.I):
                self.report.setdefault("offline_at_s", []).append(self.elapsed())
                return
            time.sleep(.5)
        raise ValueError("no proof of offline state")

    def elapsed(self):
        return round(time.monotonic() - self.start, 3)

    def wait_presented(self, name):
        # UI markers are emitted before Android presents the corresponding
        # buffers. Watch this app's SurfaceView, not the system compositor FPS.
        layers = self.shell("dumpsys", "SurfaceFlinger", "--list", optional=True)
        layer = re.search(r"[a-fA-F0-9]+ SurfaceView\[" + re.escape(PACKAGE)
                          + r"/[\w.$]+\]\(BLAST\)#\d+", layers)
        if layer:
            baseline = None
            deadline = time.monotonic() + 30
            while time.monotonic() < deadline:
                self.drain()
                history = self.shell("dumpsys", "SurfaceFlinger", "--latency",
                                     shlex.quote(layer[0]), optional=True)
                # Ignore zero entries and the INT64_MAX pending-present sentinel.
                stamps = {int(m) for m in re.findall(r"^\s*\d+[ \t]+(\d+)[ \t]+\d+\s*$", history, re.M)
                          if 0 < int(m) < 2**63 - 1}
                if baseline is None:
                    if not stamps:
                        break
                    baseline = max(stamps)
                if sum(stamp > baseline for stamp in stamps) >= 2:
                    return
                time.sleep(.25)
            else:
                raise TimeoutError(f"no new Android frames for {name}")
        # Older Android images can omit per-layer presentation statistics.
        self.report.setdefault("unmeasured_presentation", []).append(name)
        time.sleep(1.5)

    def capture(self, name):
        path = self.args.out / f"{self.case:02}-{name}.png"
        if name != "failure":
            # A Godot UI transition can precede the next presented buffer.
            # Never validate a launcher, system dialog or another app's frame.
            if name in ("home", "runway", "pause", "return", "reopened"):
                self.wait_presented(name)
            window = self.shell("dumpsys", "window")
            self.drain()
            require(re.search(r"mCurrentFocus=.*?\b" + re.escape(PACKAGE) + r"/", window),
                    "preview window does not have focus")
            require(self.shell("pidof", "-s", PACKAGE, optional=True) == self.pid,
                    "preview process exited before capture")
        data = subprocess.check_output([*self.adb, "exec-out", "screencap", "-p"], timeout=30)
        path.write_bytes(data)
        if name != "failure":
            self.drain()
        check_frame(data, self.size, flight=name in ("runway", "taxi", "cut"))
        self.report.setdefault("screenshots", []).append(path.name)
        if self.case <= 1 and name in ("home", "runway", "return"):
            data = self.shell("dumpsys", "meminfo", self.pid, optional=True)
            (self.args.out / f"memory-{name}.log").write_text(data, encoding="utf-8")

    def godot_message(self, line, package):
        match = LOG_LINE.match(line)
        if not match:
            return
        pid, tid, level, tag, message = match.groups()
        if package in message and ("ANR in " in message or "Fatal signal" in message or "FATAL EXCEPTION" in message):
            raise ValueError(message)
        if pid != self.pid:
            return
        # AndroidLogger sends all Godot stderr to E, including WARNING
        # and its separate source-location and GDScript backtrace lines.
        thread = (pid, tid)
        if tag.strip() == "godot" and level == "E" and not GODOT_ERROR.search(message):
            if message.startswith("WARNING:"):
                warnings = self.report.setdefault("warnings", [])
                self.warning_threads[thread] = len(warnings)
                warnings.append(message)
                return
            if thread in self.warning_threads and WARNING_DETAIL.fullmatch(message):
                self.report["warnings"][self.warning_threads[thread]] += "\n" + message
                return
        self.warning_threads.pop(thread, None)
        if level == "F" or tag.strip() in ("AndroidRuntime", "godot") and (
                level == "E" or GODOT_ERROR.search(message)):
            raise ValueError(message)
        if tag.strip() == "godot":
            return message

    def observe(self, line):
        message = self.godot_message(line, PACKAGE)
        if not message:
            return
        marker, _, payload = message.partition(" ")
        if marker == "ANDROID_AUDIO":
            self.report["audio_driver"] = payload
            require(payload and (payload == "Dummy") == self.report["installation"]["diagnostic_no_audio"],
                    "unexpected Android audio driver")
        if marker in ("ANDROID_UI", "ANDROID_FLIGHT"):
            event = json.loads(payload)
            if marker == "ANDROID_FLIGHT":
                check_flight(event, self.args.commit)
                event["screen"] = "first_tick"
            else:
                check_ui(event)
            self.events.append(dict(event, elapsed_s=self.elapsed(), pid=self.pid, case=self.case))

    def drain(self):
        require(self.log_process.poll() is None, "lost Logcat")
        while True:
            offset = self.log.tell()
            raw = self.log.readline()
            if not raw.endswith(b"\n"):
                self.log.seek(offset)
                return
            self.observe(raw.decode(errors="replace").rstrip())

    def wait(self, screen, after, condition=lambda event: True, *, timeout=45):
        deadline = time.monotonic() + timeout
        check_pid = time.monotonic() + 5
        while time.monotonic() < deadline:
            self.drain()
            for index in range(max(after, self.cursor), len(self.events)):
                event = self.events[index]
                if event["pid"] == self.pid and event["screen"] == screen and condition(event):
                    # A batch can contain all three gesture milestones. Consume
                    # them in order so an earlier idle frame cannot prove release.
                    self.cursor = index + 1
                    return event
            if time.monotonic() >= check_pid:
                require(self.shell("pidof", "-s", PACKAGE, optional=True) == self.pid,
                        f"preview process exited while waiting for {screen}")
                check_pid = time.monotonic() + 5
            time.sleep(0.15)
        raise TimeoutError(f"missing {screen} transition after event {after}")

    def tap(self, point):
        x, y = point
        require(0 <= x < self.size[0] and 0 <= y < self.size[1], "tap outside display")
        self.shell("input", "tap", x, y)

    def launch(self):
        result = self.shell("am", "start", "-W", "-a", "android.intent.action.MAIN", "-c",
                            "android.intent.category.LAUNCHER", "-n", self.component, timeout=100)
        require("Status: ok" in result, f"activity launch failed: {result}")
        pid = self.shell("pidof", "-s", PACKAGE)
        require(pid.isdigit(), "preview process is missing")
        return pid

    def mark(self):
        self.drain()
        return len(self.events)

    def switch_mode(self, home, mode):
        start = self.mark()
        self.tap(home["settings"])
        settings = self.wait("settings", start)
        if "picker" not in settings:
            self.tap(settings["interface"])
            settings = self.wait("settings", start, lambda e: "picker" in e)
        self.tap(settings["picker"])
        option = f"option{mode}"
        popup = self.wait("settings", start, lambda e: option in e)
        self.tap(popup[option])
        self.wait("settings", start, lambda e: e["mode"] == mode and option not in e)
        self.shell("input", "keyevent", "BACK")
        return self.wait("home", start, lambda e: e["mode"] == mode)

    def pause(self, background=False, *, loading=False):
        start = self.mark()
        if background:
            self.shell("input", "keyevent", "HOME")
            require(self.launch() == self.pid, "unexpected process restart")
        else:
            self.shell("input", "keyevent", "BACK")
        return self.wait("pause", start, timeout=480 if loading else 45)

    def resume(self, menu):
        start = self.mark()
        require(not any(e["screen"] == "flight" and e["pid"] == self.pid
                        for e in self.events[self.cursor:start]), "flight resumed before explicit Continue")
        self.tap(menu["resume"])
        event = self.wait("flight", start)
        require(event["tick"] > menu["tick"], "resume did not advance the paused flight")
        require(event["throttle"] <= 0.001 and event["contacts"] == 0 and not event["cut_held"],
                "resumed with live controls")
        return event

    def multitouch(self, flight):
        start = self.mark()
        require(self.device.touch.perform_actions(gesture(flight)), "multitouch injection failed")
        self.wait("flight", start, lambda e: e["contacts"] == 2 and e["crossed"] and e["throttle"] > .05)
        self.wait("flight", start, lambda e: e["contacts"] == 2 and e["cut_held"] and e["throttle"] <= .001)
        self.wait("flight", start, lambda e: e["contacts"] == 0 and not e["cut_held"] and e["throttle"] <= .001)
        self.capture("cut")

    def run_case(self, home):
        mode = home["mode"]
        start = self.mark()
        self.tap(home["fly"])
        if self.args.extended and self.case == 1:
            self.wait("loading", start)
            paused = self.pause(background=True, loading=True)
            require(paused["tick"] == 0, "interruption missed loading")
            self.tap(paused["resume"])
        self.wait("first_tick", start, timeout=480)
        flight = self.wait("flight", start, lambda e: e["mode"] == mode and e["tick"] > 0)
        require(flight["throttle"] <= .001 and flight["contacts"] == 0, "unsafe startup controls")
        self.capture("runway")
        if self.args.extended:
            self.multitouch(flight)
        # Lift the finger. Power must hold until a cut or an interruption.
        start = self.mark()
        self.shell("input", "swipe", *flight["idle"], *flight["full"], 750)
        moving = self.wait("flight", start, lambda e: e["throttle"] > .45 and e["contacts"] == 0
                           and e["tick"] > flight["tick"] and e["taxi_m"] >= .3, timeout=90)
        self.capture("taxi")
        if not self.args.extended:
            start = self.mark()
            self.tap(flight["cut"])
            self.wait("flight", start, lambda e: e["throttle"] <= .001 and e["tick"] > moving["tick"])
        # Extended runs already exercised Cut with three fingers. Interrupt
        # the powered taxi itself so a stale throttle cannot hide behind Cut.
        menu = self.pause(background=self.args.extended)
        require(menu["tick"] >= moving["tick"], "lost the active flight on pause")
        self.capture("pause")
        self.resume(menu)
        menu = self.pause()
        start = self.mark()
        if "end" not in menu:
            x, y = menu["scroll"]
            self.shell("input", "swipe", x, y, x, max(10, y - self.size[1] // 3), 450)
            menu = self.wait("pause", start, lambda e: "end" in e)
        self.tap(menu["end"])
        home = self.wait("home", start, lambda e: e["mode"] == mode, timeout=300)
        self.capture("return")
        return home

    def drive(self):
        # A unique fence in a dedicated AVD avoids clearing unrelated logs and
        # excludes previous launches even after an Android PID has been reused.
        token = secrets.token_hex(12)
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            self.shell("log", "-t", "OpenRCLab", token)
            time.sleep(.15)
            if token.encode() in self.log.read():
                break
        else:
            raise TimeoutError("Logcat did not capture launch fence")
        self.pid = self.launch()
        # Cold shader and scenery preparation on software GLES can exceed 150 s.
        home = self.wait("home", 0, timeout=600)
        if self.report["installation"]["diagnostic_no_audio"]:
            require(self.report.get("audio_driver") == "Dummy", "missing diagnostic audio marker")
        require(home["mode"] == 2, "expected Mode 2 in a fresh profile")
        self.capture("home")
        for self.case in range(1, self.args.cycles + 1):
            if self.args.extended and self.case == 2:
                home = self.switch_mode(home, 1)
            home = self.run_case(home)
            self.report["completed"] = self.case
            print(f"Completed Android flight {self.case}/{self.args.cycles} in {self.elapsed()} s", flush=True)
        if self.args.extended:
            self.shell("input", "keyevent", "HOME")
            self.shell("am", "kill", PACKAGE)
            deadline = time.monotonic() + 12
            while self.shell("pidof", "-s", PACKAGE, optional=True):
                if time.monotonic() > deadline:
                    raise TimeoutError("process remained alive in background")
                time.sleep(.2)
            self.drain()
            start = len(self.events)
            previous, self.pid = self.pid, self.launch()
            require(previous != self.pid, "missing cold process restart")
            self.wait("home", start, lambda e: e["mode"] == 1, timeout=600)
            self.capture("reopened")
        self.check_offline()
        require(self.shell("pidof", "-s", PACKAGE) == self.pid, "preview exited unexpectedly")
        self.drain()

    def run(self):
        self.prepare()
        log = self.args.out / "logcat.log"
        cmd = [*self.adb, "logcat", "-v", "threadtime", "-T", "1", "-s", "OpenRCLab:I", "godot:I",
               "ActivityManager:I", "AndroidRuntime:E", "libc:F", "DEBUG:F"]
        with log.open("xb") as output, log.open("rb") as self.log:
            with subprocess.Popen(cmd, stdout=output, stderr=subprocess.STDOUT) as self.log_process:
                try:
                    self.drive()
                except Exception:
                    try:
                        self.capture("failure")
                    except Exception as exc:
                        self.report["failure_capture_error"] = str(exc)
                    raise
                finally:
                    self.log_process.terminate()
                    try:
                        self.log_process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        self.log_process.kill()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifact", type=Path, required=True, help="preview.json and the APK or AAB for this mode")
    parser.add_argument("--out", type=Path, required=True, help="new evidence directory")
    parser.add_argument("--serial", required=True, help="fresh disposable emulator owned by this job")
    parser.add_argument("--commit", required=True)
    parser.add_argument("--api", type=int, default=36)
    parser.add_argument("--width", type=int, choices=(1920, 2400), default=1920)
    parser.add_argument("--page-size", type=int, choices=(4096, 16384), default=4096)
    parser.add_argument("--mode", choices=("apk", "splits"), default="apk")
    parser.add_argument("--abi", choices=("arm64-v8a", "x86_64"), default="arm64-v8a")
    parser.add_argument("--extended", action="store_true", help="two modes, three contacts, interruption and restart")
    parser.add_argument("--cycles", type=int)
    args = parser.parse_args()
    if args.cycles is None:
        args.cycles = 2 if args.extended else 1
    if not ((2 if args.extended else 1) <= args.cycles <= 10):
        parser.error("expected 1–10 cycles (at least 2 for extended)")
    if not re.fullmatch("emulator-[0-9]{4}", args.serial) or not re.fullmatch("[a-f0-9]{40}", args.commit):
        parser.error("expected emulator-NNNN and a full lowercase commit")
    out = args.out.resolve()
    if out.is_relative_to(args.artifact.resolve()) or out.is_relative_to(Path(__file__).resolve().parents[2] / "app"):
        parser.error("keep evidence outside the artifact directory and app/")
    out.mkdir(parents=True)
    os.environ["OPENRC_TELEMETRY_DISABLE"] = "1"
    report = dict(format="openrc-android-virtual v1", ok=False, extended=args.extended, expected=args.cycles,
                  completed=0, serial=args.serial, commit=args.commit, mode=args.mode, api=args.api, abi=args.abi)
    start = time.monotonic()
    try:
        Journey(args, report).run()
        require(report["completed"] == args.cycles, "incomplete run")
        report["ok"] = True
    except Exception as exc:
        report["error"] = f"{type(exc).__name__}: {exc}"
        print(report["error"], file=sys.stderr)
    finally:
        report["elapsed_s"] = round(time.monotonic() - start, 3)
        (out / "summary.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
