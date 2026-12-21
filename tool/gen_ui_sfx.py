#!/usr/bin/env python3
"""Sintetizador de los sonidos de interfaz y de la ruleta (solo stdlib).

Igual que `gen_music.py`, todo se genera por síntesis: sin muestras de
terceros, sin licencias que cuidar y reproducible bit a bit (semilla fija).

Genera:
  assets/audio/click.wav          «toc» de pieza de plástico al pulsar un botón
  assets/audio/roulette_tick.wav  «clac» de la lengüeta contra cada clavija
  assets/audio/roulette_spin.wav  zumbido de arranque al lanzar la rueda
  assets/audio/roulette_win.wav   fanfarria corta al detenerse en el premio
  assets/audio/music/roulette_loop.wav
                                  música de feria en bucle mientras gira

Uso:  python tool/gen_ui_sfx.py
"""
import math
import os
import random
import wave
from array import array

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_DIR = os.path.join(ROOT, "assets", "audio")
MUSIC_DIR = os.path.join(SFX_DIR, "music")

# Los efectos usan el mismo formato que los existentes (16 bit, 44.1 kHz,
# mono); la música, la mitad de muestreo para no engordar el paquete.
SFX_SR = 44100
MUSIC_SR = 22050


# ── Utilidades ──────────────────────────────────────────────────────────────

def write_wav(path, buf, sr, peak):
    """Normaliza [buf] a [peak] (0..1) y lo escribe como PCM de 16 bit."""
    top = max(1e-9, max(abs(x) for x in buf))
    gain = peak / top
    pcm = array("h", (int(max(-1.0, min(1.0, x * gain)) * 32767) for x in buf))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def edge_fade(buf, sr, fade_in=0.001, fade_out=0.004):
    """Rampa corta en los extremos para que el clip no chasquee al cortarse."""
    a = max(1, int(fade_in * sr))
    r = max(1, int(fade_out * sr))
    n = len(buf)
    for i in range(min(a, n)):
        buf[i] *= i / a
    for i in range(min(r, n)):
        buf[n - 1 - i] *= i / r


def add_ping(buf, sr, start_s, freq, tau, vol, freq_end=None, glide=0.0):
    """Senoide amortiguada (exp(-t/tau)): el «cuerpo» resonante de un golpe.

    Con [freq_end] la frecuencia cae de [freq] a [freq_end] en [glide] s,
    como el plástico que se asienta tras el impacto.
    """
    start = int(start_s * sr)
    length = int(tau * 7 * sr)
    phase = 0.0
    for i in range(length):
        idx = start + i
        if idx >= len(buf):
            break
        t = i / sr
        f = freq
        if freq_end is not None and glide > 0:
            k = min(1.0, t / glide)
            f = freq + (freq_end - freq) * k
        phase += 2 * math.pi * f / sr
        buf[idx] += math.sin(phase) * vol * math.exp(-t / tau)


def add_noise_burst(buf, sr, start_s, length_s, vol, rng):
    """Ráfaga de ruido muy corta y diferenciada (paso alto): el transitorio."""
    start = int(start_s * sr)
    length = max(1, int(length_s * sr))
    prev = 0.0
    for i in range(length):
        idx = start + i
        if idx >= len(buf):
            break
        x = rng.uniform(-1, 1)
        buf[idx] += (x - prev) * 0.5 * vol * (1 - i / length)
        prev = x


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)


def osc(kind, phase, duty=0.5):
    p = phase % 1.0
    if kind == "pulse":
        return 1.0 if p < duty else -1.0
    if kind == "tri":
        return 4 * abs(p - 0.5) - 1
    if kind == "sine":
        return math.sin(2 * math.pi * p)
    raise ValueError(kind)


def add_note(buf, sr, start_s, dur_s, freq, kind="pulse", vol=0.3, duty=0.5,
             attack=0.004, release=0.04, vibrato=0.0, wrap=False):
    """Nota con envolvente ataque/sostenido/caída.

    Con [wrap] lo que se salga del final vuelve al principio: así un bucle
    no pierde la cola de su última nota y empalma sin costura.
    """
    n = len(buf)
    start = int(start_s * sr)
    dur = max(1, int(dur_s * sr))
    a = max(1, int(attack * sr))
    r = max(1, int(release * sr))
    total = dur + r
    for i in range(total):
        idx = start + i
        if idx >= n:
            if not wrap:
                break
            idx -= n
        if i < a:
            env = i / a
        elif i < dur:
            env = 1.0
        else:
            env = max(0.0, 1 - (i - dur) / r)
        t = i / sr
        f = freq * (1 + vibrato * math.sin(2 * math.pi * 6 * t)) if vibrato else freq
        buf[idx] += osc(kind, f * t, duty) * vol * env


def lowpass(buf, alpha, circular=False):
    """Paso bajo de un polo.

    Con [circular] el filtro arranca en el estado con el que termina el clip:
    en un bucle, el final y el principio quedan continuos y no hay «clic» en
    la costura.
    """
    y = 0.0
    if circular:
        for x in buf:
            y += alpha * (x - y)
    for i in range(len(buf)):
        y += alpha * (buf[i] - y)
        buf[i] = y


# ── Efectos de interfaz ─────────────────────────────────────────────────────

def make_click():
    """«Toc» de pieza de plástico: corto (≈70 ms), suave y con algo de cuerpo.

    Se oye en cada botón, así que no puede cansar: nada de agudos chillones y
    un pico bastante más bajo que los efectos del juego.
    """
    rng = random.Random("click")
    sr = SFX_SR
    buf = [0.0] * int(0.07 * sr)
    add_noise_burst(buf, sr, 0.0, 0.0015, 0.35, rng)
    add_ping(buf, sr, 0.0, 1650, 0.009, 0.55, freq_end=1250, glide=0.02)
    add_ping(buf, sr, 0.0, 820, 0.016, 0.35)
    edge_fade(buf, sr, fade_out=0.01)
    return buf


def make_roulette_tick():
    """«Clac» seco de la lengüeta golpeando una clavija (≈45 ms).

    Más agudo y corto que el clic para no confundirse con él: suena muchas
    veces seguidas mientras la rueda va rápida y debe sonar a carraca.
    """
    rng = random.Random("tick")
    sr = SFX_SR
    buf = [0.0] * int(0.045 * sr)
    add_noise_burst(buf, sr, 0.0, 0.001, 0.5, rng)
    add_ping(buf, sr, 0.0, 2400, 0.005, 0.5)
    add_ping(buf, sr, 0.0, 1100, 0.009, 0.4)
    add_ping(buf, sr, 0.0, 380, 0.012, 0.25)
    edge_fade(buf, sr, fade_out=0.006)
    return buf


def make_roulette_spin():
    """Zumbido de arranque (≈0.45 s): ruido filtrado que barre hacia agudos.

    Filtro de estado variable con la frecuencia de corte subiendo y bajando:
    el «fiuuu» del impulso que se le da a la rueda.
    """
    rng = random.Random("spin")
    sr = SFX_SR
    n = int(0.45 * sr)
    buf = [0.0] * n
    low = band = 0.0
    damping = 0.6
    for i in range(n):
        k = i / n
        # Barrido 300 Hz → 2.6 kHz → 1.2 kHz.
        fc = 300 + 2300 * math.sin(math.pi * min(1.0, k * 1.6) / 2) - 1400 * max(0.0, k - 0.6)
        f = 2 * math.sin(math.pi * fc / sr)
        x = rng.uniform(-1, 1)
        low += f * band
        high = x - low - damping * band
        band += f * high
        env = min(1.0, k / 0.13) * (1 - k) ** 1.6
        buf[i] = band * env
    # Un «zip» tonal ascendente por debajo le da carácter de juguete.
    phase = 0.0
    for i in range(n):
        k = i / n
        phase += 2 * math.pi * (220 + 660 * k) / sr
        buf[i] += math.sin(phase) * 0.12 * min(1.0, k / 0.1) * (1 - k) ** 2
    edge_fade(buf, sr, fade_out=0.02)
    return buf


def make_roulette_win():
    """Fanfarria de premio (≈1.3 s): arpegio ascendente + acorde con brillo."""
    rng = random.Random("win")
    sr = SFX_SR
    buf = [0.0] * int(1.3 * sr)
    # Arpegio Do-Mi-Sol-Do, rápido y alegre.
    for i, note in enumerate([72, 76, 79, 84]):
        add_note(buf, sr, i * 0.085, 0.08, midi(note), "pulse", 0.28, duty=0.25,
                 release=0.05)
        add_note(buf, sr, i * 0.085, 0.08, midi(note - 12), "tri", 0.22,
                 release=0.05)
    # Acorde final sostenido con vibrato suave.
    chord_at = 4 * 0.085
    for note in (84, 88, 91):
        add_note(buf, sr, chord_at, 0.55, midi(note), "pulse", 0.14, duty=0.25,
                 attack=0.01, release=0.35, vibrato=0.004)
        add_note(buf, sr, chord_at, 0.55, midi(note - 12), "tri", 0.16,
                 attack=0.01, release=0.35)
    lowpass(buf, 0.55)
    # Destellos agudos (campanitas) repartidos sobre el acorde.
    for _ in range(7):
        start = chord_at + rng.uniform(0.0, 0.6)
        add_ping(buf, sr, start, rng.choice([2093, 2637, 3136, 4186]), 0.05, 0.12)
    edge_fade(buf, sr, fade_out=0.05)
    return buf


# ── Música de la ruleta ─────────────────────────────────────────────────────

def make_roulette_loop():
    """Música de feria en bucle (4 compases, 152 bpm, Do mayor).

    - Bajo «um-pa» (fundamental en 1 y 3, quinta en 2 y 4) y acordes en los
      contratiempos: el vals de feria de los juegos de premios.
    - Arpegio en semicorcheas que sube y baja por el acorde: sensación de
      rueda que gira.
    - Redoble de caja en crescendo en el último compás: suspense que remata
      en el primer tiempo del bucle siguiente.
    """
    rng = random.Random("roulette-loop")
    sr = MUSIC_SR
    bpm = 152
    beat = 60.0 / bpm
    bars = 4
    n = int(bars * 4 * beat * sr)
    buf = [0.0] * n

    # I - IV - V - I en Do mayor, como (fundamental MIDI, tríada).
    prog = [
        (48, [60, 64, 67]),
        (53, [60, 65, 69]),
        (55, [59, 62, 67]),
        (48, [60, 64, 67]),
    ]

    for b, (root, triad) in enumerate(prog):
        bar_t = b * 4 * beat
        # Bajo um-pa.
        for k in range(4):
            note = root if k % 2 == 0 else root + 7
            add_note(buf, sr, bar_t + k * beat, beat * 0.55, midi(note), "tri",
                     0.42, release=0.05, wrap=True)
        # Acordes en contratiempo.
        for k in range(4):
            t = bar_t + k * beat + beat / 2
            for note in triad:
                add_note(buf, sr, t, beat * 0.28, midi(note), "pulse", 0.06,
                         duty=0.5, release=0.03, wrap=True)
        # Arpegio giratorio: sube dos octavas y vuelve.
        tones = triad + [x + 12 for x in triad] + [triad[0] + 24]
        cycle = tones + tones[-2:0:-1]
        for k in range(16):
            note = cycle[(k + b * 3) % len(cycle)]
            add_note(buf, sr, bar_t + k * beat / 4, beat / 4 * 0.8, midi(note),
                     "pulse", 0.11, duty=0.25, release=0.02, wrap=True)

    lowpass(buf, 0.6, circular=True)

    # Percusión (después del filtro: conserva su brillo).
    def hat(t, vol):
        start = int(t * sr)
        length = int(0.025 * sr)
        prev = 0.0
        for i in range(length):
            idx = (start + i) % n
            x = rng.uniform(-1, 1)
            buf[idx] += (x - prev) * 0.5 * vol * (1 - i / length)
            prev = x

    def snare(t, vol, length_s=0.09):
        start = int(t * sr)
        length = int(length_s * sr)
        for i in range(length):
            idx = (start + i) % n
            env = (1 - i / length) ** 2
            s = rng.uniform(-1, 1) * 0.8 + math.sin(2 * math.pi * 200 * i / sr) * 0.2
            buf[idx] += s * vol * env

    def kick(t, vol):
        start = int(t * sr)
        length = int(0.12 * sr)
        phase = 0.0
        for i in range(length):
            idx = (start + i) % n
            k = i / length
            phase += 2 * math.pi * (120 - 70 * k) / sr
            buf[idx] += math.sin(phase) * vol * (1 - k) ** 2

    for b in range(bars):
        bar_t = b * 4 * beat
        for k in range(8):
            hat(bar_t + k * beat / 2, 0.10 if k % 2 else 0.06)
        kick(bar_t, 0.5)
        kick(bar_t + 2 * beat, 0.4)
        if b < bars - 1:
            snare(bar_t + beat, 0.22)
            snare(bar_t + 3 * beat, 0.22)
        else:
            # Redoble en fusas con crescendo hacia el inicio del bucle.
            steps = 32
            for k in range(steps):
                snare(bar_t + k * (4 * beat / steps), 0.05 + 0.2 * k / steps,
                      length_s=0.05)

    return buf


def main():
    os.makedirs(MUSIC_DIR, exist_ok=True)
    outputs = [
        (os.path.join(SFX_DIR, "click.wav"), make_click(), SFX_SR, 0.85),
        (os.path.join(SFX_DIR, "roulette_tick.wav"), make_roulette_tick(), SFX_SR, 0.9),
        (os.path.join(SFX_DIR, "roulette_spin.wav"), make_roulette_spin(), SFX_SR, 0.75),
        (os.path.join(SFX_DIR, "roulette_win.wav"), make_roulette_win(), SFX_SR, 0.7),
        (os.path.join(MUSIC_DIR, "roulette_loop.wav"), make_roulette_loop(), MUSIC_SR, 0.8),
    ]
    for path, buf, sr, peak in outputs:
        write_wav(path, buf, sr, peak)
        secs = len(buf) / sr
        size = os.path.getsize(path) // 1024
        print(f"  {os.path.relpath(path, ROOT):38s} {secs:5.2f} s {size:4d} KB")


if __name__ == "__main__":
    main()
