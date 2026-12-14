#!/usr/bin/env python3
"""Maakt de stemclips van Velvet Table met Piper-TTS (offline, alleen een hulpmiddel; niets hiervan zit in het spel).

Model: Piper "en-us-libritts-high" (904 sprekers), getraind op LibriTTS (CC BY 4.0, http://www.openslr.org/60/).
Download: https://github.com/rhasspy/piper/releases/download/v0.0.2/voice-en-us-libritts-high.tar.gz
Installeren: pip install piper-tts numpy (ffmpeg met libvorbis moet op het pad staan).

Gebruik: python tools/voices/make_voices.py --model pad/naar/en-us-libritts-high.onnx [--only v_m1,v_f2]

Uitvoer: assets/voices/<stem>/<regel>.vox (Ogg Vorbis, mono 22,05 kHz; eigen extensie zodat Godot er geen
import van maakt: het spel laadt de bytes zelf met AudioStreamOggVorbis.load_from_buffer) en
assets/voices/voices.json (stemmen, regels, lengtes). De cast (welke spreker, tempo, toonhoogte) staat in cast.json.
"""
import argparse, json, os, subprocess, sys, tempfile, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "voices")
SR = 22050

# regel-sleutel -> tekst. Varianten van dezelfde handeling: sleutel_0, sleutel_1, ... (het spel kiest er een).
LINES = {
    # handelingen (altijd hoorbaar, kort en duidelijk)
    "check_0": "Check.", "check_1": "Check.", "check_2": "I'll check.",
    "call_0": "Call.", "call_1": "Call.", "call_2": "I call.",
    "fold_0": "Fold.", "fold_1": "Fold.", "fold_2": "I fold.",
    "bet_0": "Bet", "bet_1": "I bet",
    "raise_0": "Raise", "raise_1": "Raise",
    "raise_to_0": "Raise to", "raise_to_1": "Raise to",
    "allin_0": "All in!", "allin_1": "I'm all in.",
    "callallin_0": "I call. All in.",
    # tafelpraat (af en toe)
    "fold_chat_0": "Too rich for me.", "fold_chat_1": "I'm out.", "fold_chat_2": "Not this time.",
    "win_0": "Thank you.", "win_1": "I'll take that.", "win_2": "Ship it.", "win_3": "Thanks, everyone.",
    "win_big_0": "Yes!", "win_big_1": "What a hand!",
    "nice_hand_0": "Nice hand.", "nice_hand_1": "Well played.", "nice_hand_2": "Good call.",
    "unlucky_0": "Unlucky.", "unlucky_1": "Ouch.",
    "greet_0": "Good luck, everyone.", "greet_1": "Evening, all.", "greet_2": "Let's play.",
    "bust_0": "Good game, everyone.", "bust_1": "That's me done.",
    "think_0": "Hmm.", "think_1": "Let me think.",
    "split_0": "Split pot.",
}

ONES = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
        "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
TENS = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]

def words(n: int) -> str:
    if n < 20:
        return ONES[n]
    t, o = divmod(n, 10)
    return TENS[t] + ("" if o == 0 else "-" + ONES[o])

# getallen als losse woordgroepen: 1..99, "hundred", "thousand". Het spel zet een bedrag hiermee in elkaar.
for n in range(1, 100):
    LINES["n%d" % n] = words(n)
LINES["hundred"] = "hundred"
LINES["thousand"] = "thousand"

# alleen voor de dealerstem (cast: "dealer": true): straten, kaarten, beurt en winnaar
DEALER_LINES = {
    "d_flop": "The flop.", "d_turn": "The turn.", "d_river": "The river.", "d_showdown": "Showdown.",
    "d_your_turn": "Your action.", "d_you": "You", "d_seat": "Seat", "d_wins": "wins.", "d_win_you": "You win.",
    "d_split": "Split pot.", "d_new_hand": "New hand.", "d_pot": "The pot is",
}
RANKS = {"2": "Two", "3": "Three", "4": "Four", "5": "Five", "6": "Six", "7": "Seven", "8": "Eight", "9": "Nine",
         "T": "Ten", "J": "Jack", "Q": "Queen", "K": "King", "A": "Ace"}
SUITS = {"c": "clubs", "d": "diamonds", "h": "hearts", "s": "spades"}
for r, rn in RANKS.items():
    for s, sn in SUITS.items():
        DEALER_LINES["c_" + r + s] = "%s of %s." % (rn, sn)


def trim(x: np.ndarray, thr=0.012, pad=0.025) -> np.ndarray:
    a = np.abs(x)
    idx = np.where(a > thr)[0]
    if idx.size == 0:
        return x
    p = int(pad * SR)
    s, e = max(0, idx[0] - p), min(len(x), idx[-1] + p)
    y = x[s:e].copy()
    f = min(int(0.008 * SR), len(y) // 4)
    if f > 0:
        ramp = np.linspace(0.0, 1.0, f)
        y[:f] *= ramp
        y[-f:] *= ramp[::-1]
    return y


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True)
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    from piper import PiperVoice, SynthesisConfig
    voice = PiperVoice.load(args.model)
    cast = json.load(open(os.path.join(HERE, "cast.json"), encoding="utf-8"))
    only = set(filter(None, args.only.split(",")))
    index_path = os.path.join(OUT, "voices.json")
    index = json.load(open(index_path, encoding="utf-8")) if os.path.exists(index_path) else {"voices": {}}
    os.makedirs(OUT, exist_ok=True)
    for v in cast["voices"]:
        vid = v["id"]
        if only and vid not in only:
            continue
        d = os.path.join(OUT, vid)
        os.makedirs(d, exist_ok=True)
        cfg = SynthesisConfig(speaker_id=v["speaker"], length_scale=v.get("length_scale", 1.0),
                              noise_scale=v.get("noise_scale", 0.6), noise_w_scale=v.get("noise_w", 0.8))
        lengths = {}
        lines = dict(LINES)
        if v.get("dealer"):
            lines.update(DEALER_LINES)
        for key, text in lines.items():
            # getallen spreken we iets sneller en vlakker uit, zodat "four hundred fifty" vloeiend klinkt
            c = cfg
            if key.startswith("n") or key in ("hundred", "thousand"):
                c = SynthesisConfig(speaker_id=v["speaker"], length_scale=v.get("length_scale", 1.0) * 0.92,
                                    noise_scale=0.45, noise_w_scale=0.6)
            pcm = b"".join(ch.audio_int16_bytes for ch in voice.synthesize(text, syn_config=c))
            x = np.frombuffer(pcm, np.int16).astype(np.float32) / 32768.0
            x = trim(x)
            pk = float(np.abs(x).max()) or 1.0
            x = x * (0.89 / pk) * v.get("gain", 1.0)   # gelijk niveau voor alle stemmen
            with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
                tmp = tf.name
            with wave.open(tmp, "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
                w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
            pitch = v.get("pitch", 1.0)
            af = []
            if abs(pitch - 1.0) > 1e-3:   # toonhoogte iets verschuiven zonder het tempo te veranderen
                af.append("asetrate=%d,aresample=%d,atempo=%.4f" % (int(SR * pitch), SR, 1.0 / pitch))
            out = os.path.join(d, key + ".vox")
            cmd = ["ffmpeg", "-v", "error", "-y", "-i", tmp] + (["-af", ",".join(af)] if af else []) + \
                  ["-ac", "1", "-ar", str(SR), "-c:a", "libvorbis", "-q:a", "4", "-f", "ogg", out]
            subprocess.run(cmd, check=True)
            os.unlink(tmp)
            lengths[key] = round(len(x) / SR, 3)
        index["voices"][vid] = {"gender": v["gender"], "label": v["label"], "speaker": v["speaker"],
                                "dealer": bool(v.get("dealer", False))}
        print(vid, "klaar:", len(lengths), "regels", flush=True)
    index["lines"] = sorted(LINES.keys())
    index["dealer_lines"] = sorted(DEALER_LINES.keys())
    index["sample_rate"] = SR
    index["source"] = "Piper TTS, model en-us-libritts-high (LibriTTS, CC BY 4.0)"
    json.dump(index, open(index_path, "w", encoding="utf-8"), indent=1, sort_keys=True)


if __name__ == "__main__":
    main()
