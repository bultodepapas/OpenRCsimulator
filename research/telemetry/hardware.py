"""TELEM-29 closed categories. Keep raw names and unsupported data out of the wire format."""


def codes(values):
    return values.split() + ["unknown"]


HARDWARE = {
    "cpu_series": codes("intel_core_2_7 intel_core_8_10 intel_core_11_12 intel_core_13_14 intel_ultra "
                        "ryzen_1000_3000 ryzen_4000_5000 ryzen_6000_7000 ryzen_8000_9000 ryzen_ai "
                        "apple_m1 apple_m2 apple_m3 apple_m4 apple_m5"),
    "physical_cores": codes("le2 3_4 5_6 7_8 9_12 13_16 17_plus"),
    "ram_detail": codes("le4 5_8 9_12 13_16 17_24 25_32 33_48 49_64 65_plus"),
    "gpu_type": codes("discrete laptop_discrete integrated unified software"),
    "vram_capacity": codes("le2 3_4 5_6 7_8 9_12 13_16 17_24 25_plus shared unified"),
    "os_series": codes("windows_10 windows_11 macos_12_14 macos_15 macos_26 macos_27 linux_5 linux_6 linux_7"),
    "form_factor": codes("desktop laptop handheld"),
}

PIXELS = codes("below1080p 1080p 1440p 2160p above2160p")
WORKLOAD = {
    "gpu_generation": codes("gtx_10 gtx_16 rtx_20 rtx_30 rtx_40 rtx_50 rx_500 rx_5000 rx_6000 rx_7000 rx_9000 "
                            "radeon_integrated intel_arc_a intel_arc_b intel_integrated apple_m1 apple_m2 "
                            "apple_m3 apple_m4 apple_m5 software"),
    "gpu_model": codes("gtx_1050_ti gtx_1060 gtx_1650 gtx_1660_super rtx_2060 rtx_2070 rtx_3050 rtx_3060 "
                       "rtx_3060_ti rtx_3070 rtx_3080 rtx_3090 rtx_4060 rtx_4060_ti rtx_4070 rtx_4080 rtx_4090 "
                       "rtx_5060 rtx_5070 rtx_5080 rtx_5090 rtx_3050_laptop rtx_3060_laptop rtx_4050_laptop "
                       "rtx_4060_laptop rtx_4070_laptop rtx_5060_laptop rx_580 rx_6600 rx_6700_xt rx_7600 "
                       "rx_7800_xt rx_9070_xt radeon_780m uhd_630_igpu iris_xe_igpu arc_a770 arc_b580 "
                       "apple_m1 apple_m2 apple_m3 apple_m4 apple_m5 steam_deck"),
    "window_size": codes("1280x720 1366x768 1600x900 1920x1080 1920x1200 2560x1440 2560x1600 3440x1440 3840x2160 other"),
    "display_class": PIXELS,
    "render_class": [*PIXELS, "mixed"],
    "refresh_hz": codes("le60 61_90 91_120 121_144 145_165 166_240 241_plus"),
    "window_mode": codes("windowed maximized fullscreen exclusive"),
    "scaling": codes("bilinear fsr fsr2 fsr3 dlss metalfx_spatial metalfx_temporal"),
    "render_scale": codes("le50 51_67 68_75 76_99 native above100 mixed"),
    "scene_detail": codes("low medium high extreme"),
    "shadows": codes("current low medium high ultra"),
    "msaa": codes("off 2x 4x 8x"),
    "graphics_selection": codes("automatic manual"),
}
