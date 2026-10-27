#!/usr/bin/env python3
"""NinaPro (.mat) -> запись .emgr для реплея в игре (ReplayEmgSource, ГДД 15.2).

Берёт два канала — сгибатели (A, «Сжать») и разгибатели (B, «Разжать») — и метки движений
из restimulus, вырезает кусок записи с выбранными движениями и пишет .emgr (формат —
src/client/core/emg/emg_recording.gd).

По умолчанию — NinaPro DB2/DB3, упражнение B (файлы *_E1_A1.mat), 2 кГц:
  движение 6 «пальцы сжаты в кулак»   -> squeeze
  движение 5 «разведение всех пальцев» -> open
  электрод 9 (поверхностный сгибатель пальцев) -> канал A,
  электрод 10 (разгибатель пальцев)            -> канал B.
Остальные движения внутри куска помечаются other. Сигнал пишется в микровольтах: пороги
калибровки в игре рассчитаны на шум покоя от 0,005 единиц, а вольты для них слишком мелкие.

Нужны numpy и scipy:  python3 -m pip install numpy scipy

Пример:
  python3 src/tools/ninapro_to_emgr.py S1_E1_A1.mat \\
      -o src/client/assets/emg/replays/db3_s1.emgr --title "NinaPro DB3, испытуемый 1"

Записи — в папке ассетов (в git до релиза не попадают). Условия использования датасета
проверить до показа (ГДД 15.2).
"""

import argparse
import json
import struct
import sys

try:
    import numpy as np
    from scipy.io import loadmat
except ImportError:
    sys.exit("нужны numpy и scipy: python3 -m pip install numpy scipy")

MAGIC = b"EMGR"
VERSION = 1


def segments(labels):
    """Непрерывные участки одинаковой ненулевой метки: [(метка, начало, конец)], в отсчётах."""
    edges = np.flatnonzero(np.diff(labels)) + 1
    bounds = np.concatenate(([0], edges, [len(labels)]))
    return [(int(labels[a]), int(a), int(b)) for a, b in zip(bounds[:-1], bounds[1:]) if labels[a] != 0]


def convert(mat, flexor, extensor, squeeze, open_, rate, margin_s, scale):
    if "emg" not in mat:
        sys.exit("в файле нет emg — это точно запись NinaPro?")
    emg = np.asarray(mat["emg"], dtype=np.float64)
    raw_labels = mat.get("restimulus", mat.get("stimulus"))
    labels = np.asarray(raw_labels if raw_labels is not None else [], dtype=np.int64).ravel()
    if labels.size != emg.shape[0]:
        sys.exit("в файле нет restimulus/stimulus той же длины, что emg")
    for electrode in (flexor, extensor):
        if not 1 <= electrode <= emg.shape[1]:
            sys.exit("электрода %d нет: в записи их %d" % (electrode, emg.shape[1]))
    found = segments(labels)
    chosen = [s for s in found if s[0] in (squeeze, open_)]
    if not chosen:
        present = sorted({s[0] for s in found})
        sys.exit("движений %d и %d в записи нет; есть: %s" % (squeeze, open_, present))
    margin = int(margin_s * rate)
    begin = max(0, min(s[1] for s in chosen) - margin)
    end = min(len(labels), max(s[2] for s in chosen) + margin)
    names = {squeeze: "squeeze", open_: "open"}
    out_labels = []
    for label, a, b in found:
        if b > begin and a < end:
            out_labels.append([round((max(a, begin) - begin) / rate, 4), round((min(b, end) - begin) / rate, 4), names.get(label, "other")])
    channels = emg[begin:end, [flexor - 1, extensor - 1]] * scale
    return channels.astype("<f4"), out_labels


def write(path, samples, rate, kind, title, labels):
    header = json.dumps(
        {"version": VERSION, "rate_hz": float(rate), "kind": kind, "title": title, "labels": labels},
        ensure_ascii=False,
    ).encode("utf-8")
    with open(path, "wb") as out:
        out.write(MAGIC)
        out.write(struct.pack("<I", len(header)))
        out.write(header)
        out.write(samples.tobytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("mat", help="файл NinaPro .mat")
    parser.add_argument("-o", "--output", required=True, help="куда писать .emgr")
    parser.add_argument("--title", default="", help="подпись источника в игре")
    parser.add_argument("--flexor", type=int, default=9, help="электрод сгибателей -> канал A (с 1)")
    parser.add_argument("--extensor", type=int, default=10, help="электрод разгибателей -> канал B (с 1)")
    parser.add_argument("--squeeze", type=int, default=6, help="номер движения «сжать» в restimulus")
    parser.add_argument("--open", dest="open_", type=int, default=5, help="номер движения «разжать»")
    parser.add_argument("--rate", type=float, default=0.0, help="частота, Гц; по умолчанию из файла или 2000")
    parser.add_argument("--kind", choices=["raw", "envelope"], default="raw", help="envelope — для DB1 (Otto Bock, уже RMS)")
    parser.add_argument("--margin", type=float, default=2.0, help="покоя до первого и после последнего движения, с")
    parser.add_argument("--scale", type=float, default=1e6, help="множитель единиц: вольты -> микровольты")
    args = parser.parse_args()

    mat = loadmat(args.mat)
    rate = args.rate or float(np.asarray(mat.get("frequency", 2000)).ravel()[0])
    samples, labels = convert(mat, args.flexor, args.extensor, args.squeeze, args.open_, rate, args.margin, args.scale)
    title = args.title or args.mat.rsplit("/", 1)[-1]
    write(args.output, samples, rate, args.kind, title, labels)
    gestures = [l[2] for l in labels]
    print("%s: %.1f с, %d Гц, сжатий %d, раскрытий %d, прочих движений %d" % (
        args.output, len(samples) / rate, rate, gestures.count("squeeze"), gestures.count("open"), gestures.count("other")))


if __name__ == "__main__":
    main()
