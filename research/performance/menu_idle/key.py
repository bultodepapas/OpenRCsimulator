from pathlib import Path
import ctypes as c,os,time,random,sys
path=Path(__file__).resolve().parent
x=c.CDLL('libX11.so.6'); xt=c.CDLL(str(path/'libXtst.so.6'))
x.XOpenDisplay.argtypes=[c.c_char_p];x.XOpenDisplay.restype=c.c_void_p
x.XKeysymToKeycode.argtypes=[c.c_void_p,c.c_ulong];x.XKeysymToKeycode.restype=c.c_uint
x.XSync.argtypes=[c.c_void_p,c.c_int];xt.XTestFakeKeyEvent.argtypes=[c.c_void_p,c.c_uint,c.c_int,c.c_ulong]
x.XCloseDisplay.argtypes=[c.c_void_p]
d=x.XOpenDisplay(None);assert d
key=x.XKeysymToKeycode(d,0xff09);assert key
delay_ms=int(sys.argv[2])
time.sleep(delay_ms/1000)
t=time.time_ns()
assert xt.XTestFakeKeyEvent(d,key,1,0)
x.XSync(d,0)
time.sleep(.027)
assert xt.XTestFakeKeyEvent(d,key,0,0)
x.XSync(d,0)
Path(sys.argv[1]).write_text(str(t/1e9))
x.XCloseDisplay(d)
