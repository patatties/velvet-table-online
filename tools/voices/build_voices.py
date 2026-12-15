#!/usr/bin/env python3
"""Maakt de stemclips van Velvet Table uit ElevenLabs-opnamen (alleen een hulpmiddel; niets hiervan zit in het spel).

Werkwijze
1. Per stem (cast.json: ElevenLabs voice_id, zelf ontworpen met Voice Design) is in ElevenLabs met model eleven_v4
   één lange opname gemaakt van alle regels achter elkaar, gescheiden door "[pause]" (tekst: --print-script).
   Per stem twee takes: <stem>_a.mp3 en <stem>_b.mp3.
2. Dit script knipt elke take op de stiltes in precies zoveel stukken als er regels zijn, controleert dat beide
   takes per regel ongeveer even lang zijn (dan klopt de uitlijning), kiest per regel de take die het best bij de
   verwachte lengte past, knipt bij, maakt het niveau gelijk en schrijft Ogg Vorbis.

Gebruik:
  python tools/voices/build_voices.py --print-script char|dealer
  python tools/voices/build_voices.py --raw pad/naar/raw [--only m1,f2]

Uitvoer: assets/voices/<stem>/<regel>.vox (Ogg Vorbis, mono 44,1 kHz; eigen extensie zodat Godot er geen import van
maakt: het spel laadt de bytes zelf met AudioStreamOggVorbis.load_from_buffer) en assets/voices/voices.json.
Nodig: numpy en ffmpeg met libvorbis op het pad.
"""
import argparse, json, os, subprocess, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "voices")
SR = 44100
WIN = 0.01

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


def keys_for(dealer: bool) -> list:
    return list(LINES) + (list(DEALER_LINES) if dealer else [])

def text_of(k: str) -> str:
    return LINES.get(k) or DEALER_LINES[k]

def script(dealer: bool) -> str:
    return " [pause] ".join(text_of(k) for k in keys_for(dealer))


def load(path: str) -> np.ndarray:
    pcm = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "s16le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(pcm, np.int16).astype(np.float32) / 32768.0

def chunks(x: np.ndarray):
    """Stukken spraak (in frames van WIN s) met de stiltes ertussen; heel korte stiltes horen bij het woord."""
    h = int(WIN * SR)
    fr = len(x) // h
    db = 20 * np.log10(np.sqrt(np.mean(x[:fr * h].reshape(fr, h) ** 2, axis=1) + 1e-12))
    voiced = db > max(np.percentile(db, 95) - 38, -60)
    out, i = [], 0
    while i < fr:
        if voiced[i]:
            j = i
            while j < fr and voiced[j]:
                j += 1
            if out and (i - out[-1][1]) * WIN < 0.05:
                out[-1][1] = j
            else:
                out.append([i, j])
            i = j
        else:
            i += 1
    return out, fr

def segments(x: np.ndarray, texts: list, mu=6.0, maxk=8):
    """Verdeel de opname in len(texts) opeenvolgende regels. Dynamisch programmeren over de stukken spraak:
    een regel moet ongeveer zo lang zijn als zijn tekst (naar het tempo van de opname) en een grens tussen
    twee regels ligt bij voorkeur in een lange stilte. Zo telt een pauze binnen "sixty ... seven" niet als grens."""
    ch, fr = chunks(x)
    M, N = len(ch), len(texts)
    if M < N:
        raise RuntimeError("te weinig stukken spraak: %d voor %d regels" % (M, N))
    chars = np.array([len(t) for t in texts], float)
    exp = chars / chars.sum() * sum(b - a for a, b in ch) * WIN * 0.9
    INF = 1e18
    cost = np.full((N + 1, M + 1), INF)
    back = np.zeros((N + 1, M + 1), int)
    cost[0][0] = 0
    for n in range(1, N + 1):
        for m in range(n, M - (N - n) + 1):
            best, bk = INF, -1
            for k in range(1, maxk + 1):
                s = m - k
                if s < n - 1:
                    break
                if cost[n - 1][s] >= INF:
                    continue
                d = (ch[m - 1][1] - ch[s][0]) * WIN
                c = cost[n - 1][s] + np.log(d / exp[n - 1]) ** 2
                if n < N and m < M:
                    c -= mu * min((ch[m][0] - ch[m - 1][1]) * WIN, 0.6)
                if c < best:
                    best, bk = c, s
            cost[n][m], back[n][m] = best, bk
    if cost[N][M] >= INF:
        raise RuntimeError("geen indeling gevonden")
    res, m = [], M
    for n in range(N, 0, -1):
        s = back[n][m]
        res.append((s, m))
        m = s
    res.reverse()
    h = int(WIN * SR)
    out = []
    for s, m in res:
        a, b = ch[s][0], ch[m - 1][1]
        lo = (ch[s - 1][1] + a) // 2 if s > 0 else 0          # niet verder dan halverwege de stilte
        hi = (b + ch[m][0]) // 2 if m < M else fr
        out.append((max(lo, a - 3) * h, min(hi, b + 6) * h))
    return out

def finish(y: np.ndarray) -> np.ndarray:
    y = y.copy()
    f = min(int(0.006 * SR), len(y) // 4)
    if f > 0:
        y[:f] *= np.linspace(0.0, 1.0, f)
        y[-f:] *= np.linspace(1.0, 0.0, f)
    # gelijk luidheidsniveau voor alle stemmen (RMS van het hardste deel), met een plafond voor de pieken
    h = int(0.05 * SR)
    fr = max(1, len(y) // h)
    rms = np.sqrt(np.mean(y[:fr * h].reshape(fr, h) ** 2, axis=1)) if len(y) >= h else np.array([np.sqrt(np.mean(y ** 2))])
    loud = float(np.percentile(rms, 90)) or 1e-4
    g = 0.12 / loud
    pk = float(np.abs(y).max()) or 1.0
    g = min(g, 0.93 / pk)
    return np.clip(y * g, -1, 1)

def encode(y: np.ndarray, out: str) -> None:
    pcm = (y * 32767).astype(np.int16).tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", "-f", "ogg", out], input=pcm, check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw")
    ap.add_argument("--only", default="")
    ap.add_argument("--print-script", choices=["char", "dealer"])
    args = ap.parse_args()
    if args.print_script:
        print(script(args.print_script == "dealer"))
        return
    cast = json.load(open(os.path.join(HERE, "cast.json"), encoding="utf-8"))
    only = set(filter(None, args.only.split(",")))
    index_path = os.path.join(OUT, "voices.json")
    index = json.load(open(index_path, encoding="utf-8")) if os.path.exists(index_path) else {"voices": {}}
    index["voices"] = {k: v for k, v in index.get("voices", {}).items() if k in {c["id"] for c in cast["voices"]}}
    report = {}
    for v in cast["voices"]:
        vid = v["id"]
        if only and vid not in only:
            continue
        keys = keys_for(v.get("dealer", False))
        takes, segs = [], []
        for t in ("a", "b"):
            p = os.path.join(args.raw, "%s_%s.mp3" % (vid, t))
            if os.path.exists(p):
                x = load(p)
                takes.append(x); segs.append(segments(x, [text_of(k) for k in keys]))
        if not takes:
            print(vid, "geen opnamen, overgeslagen"); continue
        dur = np.array([[(b - a) / SR for a, b in s] for s in segs])
        if len(takes) == 2:
            r = dur[0] / dur[1]
            bad = int(np.sum((r < 0.6) | (r > 1.67)))
            if bad > 6:
                raise RuntimeError("%s: takes lopen niet gelijk op (%d regels)" % (vid, bad))
        # verwachte lengte per regel: tekstlengte x spreektempo van deze stem
        chars = np.array([len(text_of(k)) for k in keys], float)
        rate = np.median(dur.mean(axis=0) / chars)
        d = os.path.join(OUT, vid)
        os.makedirs(d, exist_ok=True)
        for f in os.listdir(d):
            if f.endswith(".vox"):
                os.remove(os.path.join(d, f))
        picks = []
        for i, k in enumerate(keys):
            exp = chars[i] * rate
            ti = int(np.argmin([abs(dur[t][i] - exp) / exp for t in range(len(takes))])) if len(takes) == 2 else 0
            if len(takes) == 2 and abs(dur[0][i] - dur[1][i]) / max(dur[0][i], dur[1][i]) < 0.15:
                ti = 0   # beide takes ongeveer gelijk: take a
            a, b = segs[ti][i]
            encode(finish(takes[ti][a:b]), os.path.join(d, k + ".vox"))
            picks.append(ti)
        report[vid] = {"regels": len(keys), "take_b": int(sum(picks))}
        index["voices"][vid] = {"gender": v["gender"], "label": v["label"], "dealer": bool(v.get("dealer", False)),
                                "elevenlabs_voice": v["voice_id"]}
        print(vid, "klaar:", len(keys), "regels (take b:", sum(picks), ")", flush=True)
    index["lines"] = sorted(LINES.keys())
    index["dealer_lines"] = sorted(DEALER_LINES.keys())
    index["sample_rate"] = SR
    index["source"] = "ElevenLabs (eleven_v4), eigen ontworpen stemmen (Voice Design); zie tools/voices/cast.json"
    json.dump(index, open(index_path, "w", encoding="utf-8"), indent=1, sort_keys=True)


if __name__ == "__main__":
    main()
