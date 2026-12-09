#!/usr/bin/env python3
"""
S7R-d [BUILT DIFFERENT] - tone-only Windows sound scheme generator.

No voices: every sound is synthesised from sine/FM bell tones, soft plucks and a short
filtered "spark" (the electric bolt), all built on one brand motif in D major pentatonic:
    D  ->  A  ->  D'      ("S7R - d")
Output: 44.1 kHz, 16-bit, stereo WAV files in ../Sounds (or the folder given as argv[1]).

    python3 make-s7rd-tones.py [outdir]

Needs numpy + scipy. Deterministic (fixed random seed), so re-running gives identical files.
"""
import os
import sys
import wave

import numpy as np
from scipy.signal import lfilter, butter

SR = 44100
RNG = np.random.default_rng(7)

# D major pentatonic, Hz
D4, E4, Fs4, A4, B4 = 293.66, 329.63, 369.99, 440.00, 493.88
D5, E5, Fs5, A5, B5 = 587.33, 659.26, 739.99, 880.00, 987.77
D6, E6, Fs6, A6 = 1174.66, 1318.51, 1479.98, 1760.00
D3, A3, C5, Gs4, F4 = 146.83, 220.00, 523.25, 415.30, 349.23


# ----------------------------------------------------------------- primitives
def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def env(dur, attack=0.004, decay=0.35, release=0.03):
    t = t_axis(dur)
    e = np.exp(-t / max(decay, 1e-4))
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    e *= a
    r = int(SR * release)
    if r and r < len(e):
        e[-r:] *= np.linspace(1, 0, r) ** 2
    return e


def bell(f, dur, decay=0.45, amp=1.0, bright=1.0):
    """Glassy bell: sine + soft harmonic + slightly inharmonic shimmer partials."""
    t = t_axis(dur)
    parts = [(1.0, 1.0, 1.0), (2.0, 0.28 * bright, 0.6), (2.76, 0.16 * bright, 0.35), (4.07, 0.06 * bright, 0.22)]
    y = np.zeros_like(t)
    for ratio, a, dk in parts:
        y += a * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t / (decay * dk))
    return amp * y * env(dur, 0.003, 10, 0.02)


def fm(f, dur, ratio=1.41, index=2.2, decay=0.4, amp=1.0):
    """Electric FM chime (the 'bolt' timbre)."""
    t = t_axis(dur)
    idx = index * np.exp(-t / (decay * 0.5))
    y = np.sin(2 * np.pi * f * t + idx * np.sin(2 * np.pi * f * ratio * t))
    return amp * y * env(dur, 0.002, decay, 0.02)


def pluck(f, dur, decay=0.18, amp=1.0):
    t = t_axis(dur)
    y = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) + 0.12 * np.sin(6 * np.pi * f * t)
    return amp * y * env(dur, 0.002, decay, 0.015)


def sweep(f0, f1, dur, amp=1.0, decay=10.0, shape='exp'):
    t = t_axis(dur)
    if shape == 'exp':
        f = f0 * (f1 / f0) ** (t / dur)
    else:
        f = f0 + (f1 - f0) * (t / dur)
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) + 0.25 * np.sin(2 * ph)
    return amp * y * env(dur, 0.004, decay, 0.03)


def spark(dur=0.12, amp=0.25, lo=3000, hi=9000):
    """Short band-passed noise crackle: the electric bolt."""
    n = RNG.standard_normal(int(SR * dur))
    b, a = butter(2, [lo / (SR / 2), min(hi, SR / 2 - 100) / (SR / 2)], btype='band')
    y = lfilter(b, a, n)
    y /= np.max(np.abs(y)) + 1e-9
    # crackly gating
    gate = (RNG.random(len(y)) > 0.55).astype(float)
    gate = lfilter([1], [1, -0.985], gate)
    gate /= gate.max() + 1e-9
    return amp * y * (0.35 + 0.65 * gate) * env(dur, 0.001, dur / 3, 0.01)


def swoosh(dur, f0, f1, amp=0.5):
    """Filtered-noise whoosh whose band moves from f0 to f1."""
    n = RNG.standard_normal(int(SR * dur))
    out = np.zeros_like(n)
    blocks = 24
    L = len(n) // blocks + 1
    zi = None
    for k in range(blocks):
        seg = n[k * L:(k + 1) * L]
        if not len(seg):
            break
        fc = f0 * (f1 / f0) ** (k / (blocks - 1))
        b, a = butter(2, [max(80, fc * 0.6) / (SR / 2), min(SR / 2 - 200, fc * 1.6) / (SR / 2)], btype='band')
        if zi is None:
            zi = np.zeros(max(len(a), len(b)) - 1)
        seg_out, zi = lfilter(b, a, seg, zi=zi)
        out[k * L:k * L + len(seg)] = seg_out
    out /= np.max(np.abs(out)) + 1e-9
    t = t_axis(dur)
    shape = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.5
    return amp * out * shape


def place(dst, src, at):
    i = int(at * SR)
    end = min(len(dst), i + len(src))
    dst[i:end] += src[:end - i]
    return dst


def canvas(dur):
    return np.zeros(int(SR * dur))


def reverb(x, mix=0.18, size=1.0, seed=0):
    """Small Schroeder reverb (4 combs + 2 allpasses)."""
    combs = [(1557, 0.80), (1617, 0.79), (1491, 0.81), (1422, 0.78)]
    out = np.zeros(len(x))
    for d, g in combs:
        d = int((d + seed * 23) * size)
        a = np.zeros(d + 1); a[0] = 1; a[d] = -g
        out += lfilter([1], a, x)
    out /= len(combs)
    for d, g in [(225, 0.6), (556, 0.6)]:
        d = int(d * size)
        b = np.zeros(d + 1); b[0] = -g; b[d] = 1
        a = np.zeros(d + 1); a[0] = 1; a[d] = -g
        out = lfilter(b, a, out)
    return (1 - mix) * x + mix * out


def finish(mono, peak_db=-3.0, verb=0.18, tail=0.25, width=1.0):
    """Add tail, stereo reverb, gentle low-cut, normalise, fade."""
    x = np.concatenate([mono, np.zeros(int(SR * tail))])
    b, a = butter(1, 90 / (SR / 2), btype='high')
    x = lfilter(b, a, x)
    left = reverb(x, verb, 1.0, 0)
    right = reverb(x, verb, 1.07, 3)
    # tiny Haas offset for width
    off = int(0.0007 * SR * width)
    right = np.concatenate([np.zeros(off), right[:len(right) - off]]) if off else right
    st = np.stack([left, right], axis=1)
    pk = np.max(np.abs(st)) + 1e-9
    st *= (10 ** (peak_db / 20)) / pk
    f = int(0.02 * SR)
    st[-f:] *= np.linspace(1, 0, f)[:, None]
    return st


def write(path, st):
    data = (np.clip(st, -1, 1) * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


# ----------------------------------------------------------------- the scheme
def s_startup():            # sign-in: rising brand motif + shimmer + bolt spark
    c = canvas(2.4)
    for i, f in enumerate([D4, A4, D5, Fs5, A5]):
        place(c, bell(f, 1.9 - i * 0.12, 0.7, 0.55), i * 0.11)
    place(c, fm(D6, 1.3, 1.41, 1.6, 0.6, 0.35), 0.55)
    place(c, spark(0.16, 0.22), 0.52)
    pad = canvas(2.4)
    t = t_axis(2.4)
    for f in (D4, A4, Fs5):
        pad += 0.10 * np.sin(2 * np.pi * f * t)
    pad *= np.sin(np.pi * np.clip(t / 2.4, 0, 1)) ** 2
    return finish(c + pad, -2.5, 0.28, 0.6)


def s_shutdown():           # sign-off: the motif falling home
    c = canvas(1.9)
    for i, f in enumerate([A5, Fs5, D5, A4, D4]):
        place(c, bell(f, 1.5, 0.6, 0.55, 0.8), i * 0.12)
    t = t_axis(1.9)
    pad = 0.09 * (np.sin(2 * np.pi * D4 * t) + np.sin(2 * np.pi * A3 * t)) * np.sin(np.pi * np.clip(t / 1.9, 0, 1)) ** 2
    return finish(c + pad, -3, 0.28, 0.5)


def s_unlock():             # quick up-fifth + spark
    c = canvas(0.6)
    place(c, bell(A5, 0.5, 0.25, 0.7), 0.0)
    place(c, bell(D6, 0.5, 0.3, 0.8), 0.07)
    place(c, spark(0.07, 0.18), 0.06)
    return finish(c, -4, 0.18)


def s_notify():             # signature: A -> D' electric chime
    c = canvas(0.8)
    place(c, fm(A5, 0.6, 1.41, 1.8, 0.35, 0.65), 0.0)
    place(c, fm(D6, 0.7, 1.41, 1.8, 0.45, 0.8), 0.085)
    place(c, spark(0.05, 0.12, 5000, 12000), 0.085)
    return finish(c, -4, 0.2)


def s_message():            # three quick plucks
    c = canvas(0.6)
    for i, f in enumerate([D6, Fs6, A6]):
        place(c, pluck(f, 0.25, 0.08, 0.6 + 0.1 * i), i * 0.06)
    return finish(c, -6, 0.15)


def s_mail():               # soft down-third pair
    c = canvas(0.8)
    place(c, bell(Fs5, 0.6, 0.35, 0.7), 0.0)
    place(c, bell(D5, 0.7, 0.45, 0.75), 0.12)
    return finish(c, -5, 0.2)


def s_reminder():           # gentle double chime
    c = canvas(1.1)
    for k in range(2):
        place(c, bell(D6, 0.45, 0.25, 0.65), k * 0.28)
        place(c, bell(A5, 0.5, 0.3, 0.55), k * 0.28 + 0.09)
    return finish(c, -4, 0.22)


def s_alarm():              # loopable 2 s pattern
    c = canvas(2.0)
    for k in range(4):
        base = k * 0.5
        place(c, fm(A5, 0.18, 2.0, 2.5, 0.12, 0.8), base)
        place(c, fm(D6, 0.18, 2.0, 2.5, 0.12, 0.8), base + 0.12)
    return finish(c, -3, 0.08, 0.0)


def s_call():               # loopable ringtone
    c = canvas(2.6)
    for rep in range(2):
        b0 = rep * 1.1
        for i, f in enumerate([D5, Fs5, A5, D6, A5, Fs5]):
            place(c, bell(f, 0.3, 0.16, 0.6), b0 + i * 0.09)
    return finish(c, -4, 0.12, 0.0)


def s_alert():              # warning: tense major-second
    c = canvas(0.6)
    place(c, fm(E5, 0.45, 1.0, 1.2, 0.25, 0.7), 0.0)
    place(c, fm(Fs5, 0.45, 1.0, 1.2, 0.25, 0.7), 0.0)
    place(c, fm(E5, 0.35, 1.0, 1.2, 0.2, 0.5), 0.16)
    return finish(c, -4, 0.15)


def s_error():              # low, short, dissonant thud
    c = canvas(0.5)
    place(c, fm(A3, 0.42, 1.5, 3.0, 0.18, 0.8), 0.0)
    place(c, fm(Gs4 / 2 * 1.0595, 0.42, 1.5, 3.0, 0.18, 0.55), 0.0)
    place(c, fm(A3, 0.3, 1.5, 2.0, 0.12, 0.5), 0.13)
    return finish(c, -4, 0.12)


def s_question():           # rising inflection
    c = canvas(0.6)
    place(c, bell(A5, 0.35, 0.18, 0.6), 0.0)
    place(c, sweep(B5, E6, 0.28, 0.45, 0.2), 0.12)
    return finish(c, -6, 0.18)


def s_default():            # default beep: one soft blip
    c = canvas(0.3)
    place(c, fm(D6, 0.25, 1.41, 1.0, 0.1, 0.8), 0.0)
    return finish(c, -7, 0.12, 0.15)


def s_connect():            # rising zap + landing chime
    c = canvas(0.6)
    place(c, sweep(600, 1800, 0.12, 0.35, 0.3), 0.0)
    place(c, spark(0.06, 0.15), 0.1)
    place(c, bell(D6, 0.4, 0.2, 0.7), 0.11)
    return finish(c, -5, 0.15)


def s_disconnect():         # falling zap + low chime
    c = canvas(0.6)
    place(c, sweep(1800, 500, 0.14, 0.35, 0.3), 0.0)
    place(c, bell(A4, 0.4, 0.2, 0.7), 0.12)
    return finish(c, -5, 0.15)


def s_device_fail():
    c = canvas(0.6)
    place(c, sweep(1400, 300, 0.2, 0.4, 0.3), 0.0)
    place(c, fm(D4, 0.35, 1.5, 2.5, 0.15, 0.7), 0.16)
    return finish(c, -5, 0.12)


def s_battery_low():        # two descending soft tones
    c = canvas(0.9)
    place(c, bell(A5, 0.4, 0.22, 0.7), 0.0)
    place(c, bell(Fs5, 0.4, 0.22, 0.7), 0.18)
    place(c, bell(D5, 0.5, 0.3, 0.7), 0.36)
    return finish(c, -4, 0.15)


def s_battery_critical():   # urgent repeated low pulses
    c = canvas(1.1)
    for k in range(3):
        place(c, fm(D5, 0.2, 2.0, 2.5, 0.1, 0.8), k * 0.22)
        place(c, fm(A4, 0.2, 2.0, 2.5, 0.1, 0.6), k * 0.22)
    place(c, bell(D4, 0.5, 0.3, 0.6), 0.66)
    return finish(c, -3, 0.12)


def s_uac():                # serious, calm chord
    c = canvas(0.9)
    for f, d in [(D4, 0.0), (A4, 0.02), (D5, 0.04), (Fs5, 0.06)]:
        place(c, bell(f, 0.8, 0.45, 0.5, 0.6), d)
    return finish(c, -5, 0.22)


def s_print():
    c = canvas(0.6)
    place(c, pluck(A5, 0.2, 0.06, 0.6), 0.0)
    place(c, pluck(D6, 0.3, 0.1, 0.7), 0.08)
    place(c, bell(A6, 0.3, 0.15, 0.3), 0.16)
    return finish(c, -6, 0.15)


def s_recycle():            # downward whoosh into a soft thump
    c = canvas(0.6)
    place(c, swoosh(0.35, 5000, 400, 0.6), 0.0)
    place(c, pluck(D4, 0.25, 0.08, 0.6), 0.3)
    return finish(c, -6, 0.15)


def s_navigate():           # tiny, quiet tick
    c = canvas(0.06)
    place(c, pluck(D6 * 2, 0.05, 0.012, 1.0), 0.0)
    return finish(c, -18, 0.02, 0.03)


def s_menu():
    c = canvas(0.08)
    place(c, pluck(A6, 0.07, 0.015, 1.0), 0.0)
    return finish(c, -16, 0.04, 0.04)


def s_popup():              # blocked pop-up / info bar
    c = canvas(0.4)
    place(c, pluck(Fs5, 0.2, 0.06, 0.6), 0.0)
    place(c, pluck(D5, 0.25, 0.08, 0.6), 0.07)
    return finish(c, -9, 0.12)


def s_window_up():          # open / maximise / restore up
    c = canvas(0.22)
    place(c, swoosh(0.18, 700, 3500, 0.5), 0.0)
    place(c, pluck(A5, 0.12, 0.04, 0.35), 0.1)
    return finish(c, -15, 0.08, 0.06)


def s_window_down():        # close / minimise / restore down
    c = canvas(0.22)
    place(c, swoosh(0.18, 3500, 600, 0.5), 0.0)
    place(c, pluck(D5, 0.12, 0.04, 0.3), 0.1)
    return finish(c, -15, 0.08, 0.06)


def s_theme():              # theme changed: sparkle run
    c = canvas(1.4)
    for i, f in enumerate([D5, E5, Fs5, A5, B5, D6, Fs6, A6]):
        place(c, bell(f, 0.9, 0.3, 0.45), i * 0.06)
    place(c, spark(0.2, 0.15, 6000, 14000), 0.42)
    return finish(c, -5, 0.3, 0.4)


SOUNDS = {
    'S7Rd-Tone-Startup.wav': s_startup,
    'S7Rd-Tone-Shutdown.wav': s_shutdown,
    'S7Rd-Tone-Unlock.wav': s_unlock,
    'S7Rd-Tone-Notify.wav': s_notify,
    'S7Rd-Tone-Message.wav': s_message,
    'S7Rd-Tone-Mail.wav': s_mail,
    'S7Rd-Tone-Reminder.wav': s_reminder,
    'S7Rd-Tone-Alarm.wav': s_alarm,
    'S7Rd-Tone-Call.wav': s_call,
    'S7Rd-Tone-Alert.wav': s_alert,
    'S7Rd-Tone-Error.wav': s_error,
    'S7Rd-Tone-Question.wav': s_question,
    'S7Rd-Tone-Default.wav': s_default,
    'S7Rd-Tone-Connect.wav': s_connect,
    'S7Rd-Tone-Disconnect.wav': s_disconnect,
    'S7Rd-Tone-DeviceFail.wav': s_device_fail,
    'S7Rd-Tone-BatteryLow.wav': s_battery_low,
    'S7Rd-Tone-BatteryCritical.wav': s_battery_critical,
    'S7Rd-Tone-UAC.wav': s_uac,
    'S7Rd-Tone-Print.wav': s_print,
    'S7Rd-Tone-Recycle.wav': s_recycle,
    'S7Rd-Tone-Navigate.wav': s_navigate,
    'S7Rd-Tone-Menu.wav': s_menu,
    'S7Rd-Tone-Popup.wav': s_popup,
    'S7Rd-Tone-WindowUp.wav': s_window_up,
    'S7Rd-Tone-WindowDown.wav': s_window_down,
    'S7Rd-Tone-Theme.wav': s_theme,
}

if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Sounds')
    os.makedirs(out, exist_ok=True)
    for name, fn in SOUNDS.items():
        st = fn()
        write(os.path.join(out, name), st)
        print(f'{name:34s} {len(st) / SR:5.2f}s')
