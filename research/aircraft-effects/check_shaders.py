"""Run the effect math on a Linux surfaceless Mesa OpenGL ES 3 context."""
import ctypes as c
import os
from pathlib import Path

import numpy as np

os.environ.setdefault("EGL_PLATFORM", "surfaceless")
os.environ.setdefault("LIBGL_ALWAYS_SOFTWARE", "1")
egl = c.CDLL("libEGL.so.1")
gl = c.CDLL("libGLESv2.so.2")
P, I, U, S = c.c_void_p, c.c_int, c.c_uint, c.c_char_p


def bind(lib, name, result, *args):
    f = getattr(lib, name)
    f.restype, f.argtypes = result, args
    return f


def require(ok, what):
    if not ok:
        raise RuntimeError(what)


def context():
    display = bind(egl, "eglGetDisplay", P, P)(None)
    require(display and bind(egl, "eglInitialize", U, P, P, P)(display, None, None), "EGL init")
    config, count = P(), I()
    # Pbuffer, ES 3, 8-bit R/G/B/A.
    attrs = (I * 13)(0x3033, 1, 0x3040, 64, 0x3024, 8, 0x3023, 8, 0x3022, 8, 0x3021, 8, 0x3038)
    choose = bind(egl, "eglChooseConfig", U, P, P, P, I, P)
    require(choose(display, attrs, c.byref(config), 1, c.byref(count)) and count.value, "ES3 config")
    surface = bind(egl, "eglCreatePbufferSurface", P, P, P, P)(
        display, config, (I * 5)(0x3057, 256, 0x3056, 1, 0x3038))
    ctx = bind(egl, "eglCreateContext", P, P, P, P, P)(display, config, None, (I * 3)(0x3098, 3, 0x3038))
    current = bind(egl, "eglMakeCurrent", U, P, P, P, P)
    require(ctx and surface and current(display, surface, surface, ctx), "ES3 context")
    label = bind(gl, "glGetString", S, U)
    print(label(0x1F01).decode(), label(0x1F02).decode())
    return display, surface, ctx


def status(obj, kind, code):
    result = I()
    bind(gl, "glGet"+kind+"iv", None, U, U, P)(obj, code, c.byref(result))
    if not result.value:
        buf = c.create_string_buffer(4096)
        bind(gl, "glGet"+kind+"InfoLog", None, U, I, P, P)(obj, len(buf), None, buf)
        raise RuntimeError(buf.value.decode())


def execute(functions, body):
    vert = """#version 300 es
    void main() {
        vec2 p = vec2(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0);
        gl_Position = vec4(p, 0.0, 1.0);
    }"""
    frag = ("#version 300 es\nprecision highp float;\nprecision highp int;\n"
            + functions + "\nout vec4 color;\nvoid main() { float x = gl_FragCoord.x / 256.0;\n"
            + body + "\n}\n")
    program = bind(gl, "glCreateProgram", U)()
    try:
        for stage, code in [(0x8B31, vert), (0x8B30, frag)]:
            shader = bind(gl, "glCreateShader", U, U)(stage)
            try:
                src = S(code.encode())
                bind(gl, "glShaderSource", None, U, I, P, P)(shader, 1, c.byref(src), None)
                bind(gl, "glCompileShader", None, U)(shader)
                status(shader, "Shader", 0x8B81)
                bind(gl, "glAttachShader", None, U, U)(program, shader)
            finally:
                bind(gl, "glDeleteShader", None, U)(shader)
        bind(gl, "glLinkProgram", None, U)(program)
        status(program, "Program", 0x8B82)
        bind(gl, "glUseProgram", None, U)(program)
        bind(gl, "glViewport", None, I, I, I, I)(0, 0, 256, 1)
        bind(gl, "glDisable", None, U)(0x0BD0)  # GL_DITHER
        bind(gl, "glDrawArrays", None, U, I, I)(4, 0, 3)
        pixels = np.empty((256, 4), dtype=np.uint8)
        bind(gl, "glReadPixels", None, I, I, I, I, U, U, P)(0, 0, 256, 1, 0x1908, 0x1401, pixels.ctypes.data)
        require(bind(gl, "glGetError", U)() == 0, "GL error")
        return pixels
    finally:
        bind(gl, "glUseProgram", None, U)(0)
        bind(gl, "glDeleteProgram", None, U)(program)


# Each row is a diagnostic strip. The reference uses independent closed forms.
def checks(functions):
    x = (np.arange(256) + 0.5) / 256

    def compare(label, shader, channels):
        target = np.column_stack(np.broadcast_arrays(*channels))
        require(target.shape == (256, 4) and np.isfinite(target).all(), label + " invalid target")
        actual = execute(functions, shader)
        expected = np.rint(255*np.clip(target, 0, 1))
        errors = np.abs(actual - expected)
        i, k = np.unravel_index(errors.argmax(), errors.shape)
        require(errors[i, k] <= 1, f"{label} pixel {i} channel {k}: {actual[i,k]} vs {expected[i,k]}")
        print(f"{label}: 256 samples, max byte error {int(errors.max())}")

    # Pixel samples sweep the annulus, including its core and outer exclusions.
    from lens_probe import hermite

    r = 0.95 + 1.6*x
    t = 2*(r-2)
    b = np.where(r < 2, hermite(r), np.where(r < 2.5, ((0.3*t-2.6)*t+4.8)*t, r))
    for yaw in [-1, 1]:
        w = 3 - yaw*0.086*b
        u = 0.5 - 0.062*b/w
        ok = (r >= 1) & (r < 2.5) & (u >= 0.001) & (u <= 0.999)
        compare(f"E1 yaw {yaw}", """
            mat3 h = mat3(vec3(-0.062, 0.0, 0.0) + YAW * vec3(-0.043,-0.043,-0.086),
                          vec3(0.0,-0.14,0.0), vec3(1.5,1.5,3.0));
            vec3 s;
            bool ok = fx_source(h, vec2(0.95+1.6*x, 0.0), vec2(0.001), 0.05, s);
            color = vec4(s.xy, s.z/5.0, ok ? 1.0 : 0.0);
        """.replace("YAW", str(float(yaw))), (np.where(ok,u,0), 0.5*ok, w/5*ok, ok))

    # A separate strip checks depth on both sides to 5 m / 65535 per code.
    depths = []
    for yaw in (-1, 1):
        w = 3 - yaw*0.086*b
        u = 0.5 - 0.062*b/w
        depths.append(np.where((r >= 1) & (r < 2.5) & (u >= 0.001) & (u <= 0.999), w, 0.0))
    raw = execute(functions, """
        vec2 bits;
        for (int i=0; i<2; i++) {
            float yaw = float(2*i-1);
            mat3 h = mat3(vec3(-0.062,0,0)+yaw*vec3(-0.043,-0.043,-0.086),
                          vec3(0,-0.14,0),vec3(1.5,1.5,3));
            vec3 s;
            bool ok = fx_source(h,vec2(0.95+1.6*x,0),vec2(0.001),0.05,s);
            bits[i] = ok ? round(s.z*13107.0) : 0.0;
        }
        color = vec4(floor(bits/256.0),mod(bits,256.0))/255.0;
    """).astype(float)
    residual = np.abs((raw[:,:2]*256 + raw[:,2:])/13107 - np.column_stack(depths))
    require(residual.max() <= 0.0001, "E1 depth")
    print(f"E1 source W, peak residual {residual.max()*1000:.5f} mm")

    # Resolve U,V independently to 16 bits. A byte of U alone is 7.53 px at 1920.
    # Diagonal rays have signed y. The first 10 pixels straddle every radial join.
    knots = np.array([1, 1.15, 1.45, 2.0, 2.5])
    r = 0.95 + 1.60*x
    r[:10] = np.repeat(knots, 2) + np.tile([-.0001, .0001], 5)
    t = 2*(r-2)
    b = np.where(r < 2, hermite(r), np.where(r < 2.5, ((0.3*t-2.6)*t+4.8)*t, r))
    for dx, dy in [(1,0), (-1,0), (0.8,-0.6), (-0.8,0.6)]:
        w = 3 - 0.086*b*dx
        uv = np.column_stack((0.5 - 0.062*dx*b/w, 0.5 - 0.14*dy*b/w))
        valid = (r >= 1) & (r < 2.5) & ((uv >= 0.001) & (uv <= 0.999)).all(1)
        shader = """
            float knots[5] = float[5](1.0,1.15,1.45,2.0,2.5);
            int i = int(gl_FragCoord.x);
            float r = 0.95 + 1.6*x;
            if (i < 10) r = knots[i/2] + ((i%2) == 0 ? -0.0001 : 0.0001);
            mat3 h = mat3(vec3(-0.105,-0.043,-0.086),vec3(0,-0.14,0),vec3(1.5,1.5,3));
            vec3 s;
            bool ok = fx_source(h, r*DIRECTION, vec2(0.001), 0.05, s);
            vec2 bits = round(s.xy*65535.0);
            color = ok ? vec4(floor(bits/256.0),mod(bits,256.0))/255.0 : vec4(0);
        """.replace("DIRECTION", f"vec2({float(dx)},{float(dy)})")
        raw = execute(functions, shader).astype(float)
        decoded = (raw[:,:2]*256 + raw[:,2:])/65535
        require(np.array_equal((decoded > 0).all(1), valid), "E1 projected bounds")
        error = np.linalg.norm((decoded[valid] - uv[valid])*[1920,1080], axis=1)
        require(error.max() <= 0.5, f"E1 projected error {error.max()} px")
        print(f"E1 axis ({dx},{dy}), peak residual {error.max():.5f} px")

    compare("E1 guards", """
        float w = x < 0.5 ? 0.04 : 0.06;
        float u = x < 0.5 ? 0.0005 : 0.0015;
        vec3 a,b;
        bool visible = fx_source(mat3(vec3(0),vec3(0),w*vec3(0.5,0.5,1)),vec2(2,0),vec2(0.001),0.05,a);
        bool padded = fx_source(mat3(vec3(0),vec3(0),vec3(u,0.5,1)),vec2(2,0),vec2(0.001),0.05,b);
        color = vec4(visible ? 1.0 : 0.0, padded ? 1.0 : 0.0, a.y, b.y);
    """, (x>=0.5, x>=0.5, (x>=0.5)*0.5, (x>=0.5)*0.5))

    # Along -X, the wet inequality at this angle is X <= -Y.
    y = (x - 0.5)*0.16
    length = np.where(np.abs(y) <= 0.06, 0.084 - y, 0)
    compare("E2 wet volume", """
        vec3 half_size = vec3(0.084,0.060,0.180);
        vec3 ray = vec3(-1.0,0.0,0.0);
        vec3 eye = vec3(1.0,(x-0.5)*0.16,0.0);
        float l = fx_wet_length(eye,ray,half_size,vec4(normalize(vec3(1,1,0)),0),2.0);
        float level = fx_wet_length(eye,ray,half_size,vec4(0,1,0,0),2.0);
        float inside = fx_wet_length(vec3(0),-ray,half_size,vec4(0,1,0,0.01),x);
        color = vec4(l/0.168,exp(-8.0*l),level/0.168,inside/0.084);
    """, (length/0.168, np.exp(-8*length), (y < 0) & (y >= -0.06), np.minimum(x/0.084,1)))

    # Row 3 has spent 20 ticks peeling at the turn. Row 6 has never departed.
    age = 96*x
    p = np.clip((age-24)/40,0,1)
    s = np.clip((age-44)/20,0,1)
    compare("E3 interrupted peel", """
        float age = 96.0*x;
        float turn = age < 44.0 ? -1.0 : 44.0;
        color = vec4(fx_row(age,turn,3.0),fx_row(age,turn,6.0),
                     fx_row(age,-1.0,3.0),fx_row(age,1.0,1.0));
    """, (np.where(age<44,p*p*(3-2*p),(1-s)**2*(0.5+1.75*s)),0,p*p*(3-2*p),0))

    # Recessed by 4 mm relative to the frame. Test a clipped back card and a parallel miss.
    slope = 7*(x-0.5)
    front, back = 0.5 + 0.026*slope/0.28, 0.5 + 0.046*slope/0.28
    visible = (back >= 0) & (back <= 1)
    compare("E4 window", """
        vec3 origin = vec3(0.0,0.0,0.004);
        vec3 ray = normalize(vec3(7.0*(x-0.5),0.0,1.0));
        vec2 size = vec2(0.140,0.065);
        vec2 a,b,z;
        bool f = fx_card(origin,ray,0.030,size,a);
        bool g = fx_card(origin,ray,0.050,size,b);
        bool h = fx_card(origin,vec3(1,0,0),0.03,size,z);
        color = vec4(a.x,b.x,f && g ? 1.0 : 0.0,h ? 1.0 : 0.0);
    """, (front, np.where(visible,back,0), visible, 0))

    for side in [-1, 1]:
        # Independent signed relief, vertical sightline, both depths and lateral parallax.
        z = side*0.003
        dx, dy = side/np.sqrt(3), (x-0.5)*4.25
        fv, bv = 0.5+(-0.008+dy*(0.030-z))/0.13, 0.5+(-0.008+dy*(0.050-z))/0.13
        ok1, ok2 = (fv>=0)&(fv<=1), (bv>=0)&(bv<=1)
        compare(f"E4 flank {side}", """
            float side = SIDE;
            vec3 p = vec3(0.013,-0.008,side*0.003);
            vec3 r = normalize(vec3(side/sqrt(3.0),(x-0.5)*4.25,1.0));
            vec2 size = vec2(0.140,0.065);
            vec2 a,b,c,d;
            bool f = fx_card(p,r,0.030,size,a);
            bool g = fx_card(p,r,0.050,size,b);
            bool h = fx_card(p,-r,0.05,size,c);
            bool j = fx_card(p,r,-0.02,size,d);
            color = vec4(f ? a.y : 0.0,g ? b.y : 0.0,h || j ? 0.0 : a.x,b.x);
        """.replace("SIDE",str(float(side))),
                (fv*ok1, bv*ok2, (0.5+(0.013+dx*(0.030-z))/0.28)*ok1,
                 (0.5+(0.013+dx*(0.050-z))/0.28)*ok2))

    # Opposite layers must not commute. Invariance under subdivision is checked separately.
    a, b = np.exp(-2*x), np.exp(-2*(1-x))
    compare("E5 cloud layers", """
        vec4 v = vec4(0,0,0,1);
        v = fx_step(v,vec3(1,0,0),2.0*x);
        v = fx_step(v,vec3(0,0,1),2.0*(1.0-x));
        vec4 w = vec4(0,0,0,1);
        for(int i=0; i<8; i++) w = fx_step(w,vec3(0.8),x/4.0);
        color = vec4(v.r,v.b,v.a,w.r+0.2*w.a);
    """, (1-a, a*(1-b), a*b, 0.8-0.6*a))

    # These four controls use the same compiler and readback path.
    f0 = ((np.array([255, 216, 145])/255 + 0.055)/1.055)**2.4
    gold = f0[None,:]+(1-f0[None,:])*(1-x[:,None])**5
    compare("F2 gold", """
        vec3 f0 = pow((vec3(255,216,145)/255.0+0.055)/1.055,vec3(2.4));
        color = vec4(finish_gold(f0,x),1.0);
    """, (*gold.T, 1))

    wavelengths = np.array([0.64,0.55,0.46])**2
    indices = np.sqrt(1 + .3306*wavelengths/(wavelengths-.175**2)
                      + 4.3356*wavelengths/(wavelengths-.106**2))
    separation = .008*np.tan(np.arcsin(x[:,None]/indices))
    deviation = 2*np.arcsin(indices*np.sin(.175*x[:,None]))-.35*x[:,None]
    compare("F3 diamond", """
        vec3 shift = finish_backing(x,0.008);
        vec3 delta = finish_prism(0.35*x);
        color = vec4(shift*250.0,(delta.b-delta.r)*64.0);
    """, (*(separation*250).T, (deviation[:,2]-deviation[:,0])*64))
    compare("F3 absolute deviations", """
        color = vec4(finish_prism(0.35*x),1.0);
    """, (*deviation.T, 1))
    offset = .008*np.tan(np.arcsin(np.sin(np.pi/3)/indices))
    spread = 2*np.arcsin(indices*np.sin(np.pi/18))
    pixel_split = np.ptp(offset)*540/(2.5*np.tan(np.deg2rad(25)))
    require(0.020 < pixel_split < 0.021, "F3 projected separation")
    print(f"F3 slab red-blue split {np.ptp(offset)*1e6:.3f} um, {pixel_split:.5f} px, "
          f"20 degree prism split {np.rad2deg(np.ptp(spread)):.4f} deg")

    for secs in [8, 16]:
        # Compare a fixed sample at t, full loop, half loop and a neighboring tick.
        ticks = (np.arange(256)-128)*15
        # Explicit samples at clock wrap, and at the wraps of p and q.
        resets = np.array([0, -60*secs, 180*secs])
        ticks[:9] = np.repeat(resets, 3) + np.tile([-1, 0, 1], 3)

        def detail(at):
            p = (at/(480*secs)+0.125)%1
            w = 1-np.abs(2*p-1)
            weight = w*w*(3-2*w)
            q = (p+0.5)%1
            return 0.5+0.5*(weight*np.sin(5*(p-0.5))+(1-weight)*np.sin(5*(q-0.5)))

        expected = [detail(ticks+d) for d in [0, secs*240, secs*120, 1]]
        require(np.ptp(expected[0]-expected[2])>0.1, "invisible half period")
        compare(f"F4 flow {secs} s", """
            float t = (floor(gl_FragCoord.x)-128.0)*15.0;
            float period = PERIOD;
            int j = int(gl_FragCoord.x);
            if (j < 9) t = float(j%3-1) + period*(j < 3 ? 0.0 : (j < 6 ? -0.25 : 0.75));
            vec4 delta = vec4(0.0,period,period*0.5,1.0);
            for(int i=0;i<4;i++){
                vec3 f = finish_flow(mod(t+delta[i],245760.0)/period,0.125);
                color[i] = 0.5+0.5*mix(sin(5.0*f.y),sin(5.0*f.x),f.z);
            }
        """.replace("PERIOD",str(float(secs*240))), expected)
        raw = execute(functions, """
            float t = (floor(gl_FragCoord.x)-128.0)*15.0;
            float period = PERIOD;
            int j = int(gl_FragCoord.x);
            if (j < 9) t = float(j%3-1) + period*(j < 3 ? 0.0 : (j < 6 ? -0.25 : 0.75));
            vec2 bits;
            for(int i=0;i<2;i++){
                vec3 f = finish_flow(mod(t+float(i),245760.0)/period,0.125);
                float value = 0.5+0.5*mix(sin(5.0*f.y),sin(5.0*f.x),f.z);
                bits[i] = round(value*65535.0);
            }
            color = vec4(floor(bits/256.0),mod(bits,256.0))/255.0;
        """.replace("PERIOD", str(float(secs*240)))).astype(float)
        measured = (raw[:,:2]*256 + raw[:,2:])/65535
        error = np.max(np.abs(measured-np.column_stack([expected[0], expected[3]])))
        require(error < .00003, f"F4 neighboring ticks {secs}: {error}")
        print(f"F4 adjacent ticks {secs} s, peak absolute error {error:.8f}")

    v = np.clip((.51-x)/.02,0,1)
    cover = v*v*(3-2*v)
    compare("F6 lava", """
        float d = (x-0.5)*0.1;
        color = vec4(finish_lava(d,0.001,x),finish_lava(d,0.001,1.0-x));
    """, (cover,cover*x,cover,cover*(1-x)))


if __name__ == "__main__":
    display, surface, ctx = context()
    try:
        checks("\n".join(Path(__file__).with_name(name).read_text(encoding="utf-8")
                         for name in ("effect_math.glsl", "finish_math.glsl")))
    finally:
        egl.eglMakeCurrent(display, None, None, None)
        bind(egl, "eglDestroyContext", U, P, P)(display, ctx)
        bind(egl, "eglDestroySurface", U, P, P)(display, surface)
        bind(egl, "eglTerminate", U, P)(display)
