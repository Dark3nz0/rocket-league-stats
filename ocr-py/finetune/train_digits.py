"""Small digit recogniser (CRNN + CTC, PyTorch) trained on the labeled cell crops of `tools/build_cell_dataset.py`.
Why not fine-tune PaddleOCR itself: on this Mac its CPU training runs at about 1 sample/s (16 h per run); finetune/run.sh keeps that
path for a GPU machine. This model is tiny (digits 0-9 only), trains in minutes on CPU and reads one cell at a time.
  /tmp/ocrvenv/e/bin/python finetune/train_digits.py [--epochs 40]     -> .cache/digits.pt, prints held-out exact-match accuracy"""
from __future__ import annotations

import argparse
import os
import random
import time

import cv2
import numpy as np
import torch
import torch.nn as nn

HERE = os.path.dirname(os.path.abspath(__file__))
CELLS = os.path.join(HERE, "..", ".cache", "cells")
H, W = 32, 96
CHARS = "0123456789"


def load(part):
    rows = [l.rstrip("\n").split("\t") for l in open(os.path.join(CELLS, part, "label.txt"), encoding="utf-8") if l.strip()]
    X, Y = [], []
    for rel, label in rows:
        if not label.isdigit():
            continue
        im = cv2.imread(os.path.join(CELLS, part, rel), cv2.IMREAD_GRAYSCALE)
        X.append(cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA))
        Y.append(label)
    return np.stack(X), Y


class CRNN(nn.Module):
    def __init__(self):
        super().__init__()
        def blk(i, o, pool):
            return nn.Sequential(nn.Conv2d(i, o, 3, padding=1), nn.BatchNorm2d(o), nn.ReLU(), nn.MaxPool2d(pool))
        self.cnn = nn.Sequential(blk(1, 32, (2, 2)), blk(32, 64, (2, 2)), blk(64, 128, (2, 1)))   # -> 128 x 4 x 24
        self.rnn = nn.GRU(128 * 4, 96, bidirectional=True, batch_first=True)
        self.out = nn.Linear(192, len(CHARS) + 1)                                                    # 0 = CTC blank

    def forward(self, x):
        f = self.cnn(x)                                   # B, C, H', W'
        b, c, h, w = f.shape
        f = f.permute(0, 3, 1, 2).reshape(b, w, c * h)
        return self.out(self.rnn(f)[0])                   # B, T, classes


def decode(logits):
    best = logits.argmax(-1).cpu().numpy()
    outs = []
    for seq in best:
        s, prev = [], 0
        for k in seq:
            if k != prev and k != 0:
                s.append(CHARS[k - 1])
            prev = k
        outs.append("".join(s))
    return outs


def batch(X, idx, aug):
    xs = X[idx].astype(np.float32) / 255.0
    if aug:
        out = []
        for im in xs:
            dx, dy = random.randint(-4, 4), random.randint(-2, 2)
            M = np.float32([[1, 0, dx], [0, 1, dy]])
            im = cv2.warpAffine(im, M, (W, H), borderMode=cv2.BORDER_REPLICATE)
            im = np.clip(im * random.uniform(0.75, 1.25) + random.uniform(-0.1, 0.1), 0, 1)
            out.append(im)
        xs = np.stack(out)
    return torch.from_numpy(xs).unsqueeze(1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=40)
    a = ap.parse_args()
    torch.manual_seed(0); random.seed(0)
    Xtr, Ytr = load("train"); Xva, Yva = load("val")
    print(f"train {len(Ytr)} crops, held-out {len(Yva)} crops", flush=True)
    model = CRNN()
    opt = torch.optim.Adam(model.parameters(), lr=2e-3)
    sched = torch.optim.lr_scheduler.OneCycleLR(opt, max_lr=3e-3, total_steps=a.epochs * (len(Ytr) // 64 + 1))
    ctc = nn.CTCLoss(blank=0, zero_infinity=True)
    t0 = time.time(); best = 0.0
    for ep in range(1, a.epochs + 1):
        model.train()
        order = np.random.permutation(len(Ytr))
        for i in range(0, len(order), 64):
            idx = order[i:i + 64]
            x = batch(Xtr, idx, True)
            tg = [torch.tensor([CHARS.index(c) + 1 for c in Ytr[j]]) for j in idx]
            lg = model(x).log_softmax(-1).permute(1, 0, 2)                      # T, B, C
            loss = ctc(lg, torch.cat(tg), torch.full((len(idx),), lg.shape[0], dtype=torch.long), torch.tensor([len(t) for t in tg]))
            opt.zero_grad(); loss.backward(); opt.step(); sched.step()
        if ep % 5 == 0 or ep == a.epochs:
            model.eval()
            with torch.no_grad():
                pred = []
                for i in range(0, len(Yva), 256):
                    pred += decode(model(batch(Xva, np.arange(i, min(i + 256, len(Yva))), False)))
            acc = sum(p == y for p, y in zip(pred, Yva)) / len(Yva)
            print(f"epoch {ep:3d}  loss {loss.item():.3f}  held-out exact {100*acc:.1f}%  ({time.time()-t0:.0f}s)", flush=True)
            if acc > best:
                best = acc; torch.save(model.state_dict(), os.path.join(HERE, "..", ".cache", "digits.pt"))
    print(f"best held-out exact-match: {100*best:.1f}%  (stock PaddleOCR mobile recogniser on the same crops: 80.5%)")


main()
