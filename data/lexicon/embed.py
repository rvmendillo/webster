"""Turns short texts into vectors with a small open model (all-MiniLM-L6-v2, Apache 2.0), so that meanings can be compared.

Only used while building: to match the senses of two dictionaries, to keep unrelated words out of a family, and to keep
near-synonyms out of the wrong answers. No vector is shipped.
"""
import concurrent.futures
import multiprocessing
import os

import numpy as np

_state = {}
WORKERS = max(1, min(4, os.cpu_count() or 1))


def _start(model, tokenizer):
    import onnxruntime as ort
    from tokenizers import Tokenizer

    options = ort.SessionOptions()
    options.intra_op_num_threads = 1
    options.inter_op_num_threads = 1
    _state["net"] = ort.InferenceSession(model, options, providers=["CPUExecutionProvider"])
    t = Tokenizer.from_file(tokenizer)
    t.enable_truncation(64)
    t.enable_padding()
    _state["tok"] = t


def _run(batch):
    found = _state["tok"].encode_batch(batch)
    ids = np.array([e.ids for e in found], dtype=np.int64)
    mask = np.array([e.attention_mask for e in found], dtype=np.int64)
    out = _state["net"].run(None, {"input_ids": ids, "attention_mask": mask, "token_type_ids": np.zeros_like(ids)})[0]
    m = mask[:, :, None].astype(np.float32)
    v = (out * m).sum(1) / np.maximum(m.sum(1), 1)
    return (v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)).astype(np.float16)


def embed(texts, model, tokenizer, size=128):
    """One unit vector of 384 numbers per text, in the order given."""
    order = sorted(range(len(texts)), key=lambda i: len(texts[i]))  # equal lengths together need less padding
    batches = [[texts[i][:400] for i in order[k:k + size]] for k in range(0, len(order), size)]
    # an executor, not a Pool: it stops with an error when a worker cannot start, where a Pool would start new ones for ever
    with concurrent.futures.ProcessPoolExecutor(WORKERS, multiprocessing.get_context("spawn"), _start, (model, tokenizer)) as pool:
        parts = list(pool.map(_run, batches, chunksize=4))
    out = np.empty((len(texts), 384), dtype=np.float16)
    if texts:
        out[order] = np.concatenate(parts)
    return out


class Vectors:
    """Vectors by text, kept in a folder so that a second build does not compute them again."""

    def __init__(self, folder, model, tokenizer):
        self.folder, self.model, self.tokenizer = folder, model, tokenizer
        self.row, self.table = {}, np.empty((0, 384), dtype=np.float16)
        if os.path.exists(os.path.join(folder, "vectors.npy")):
            self.table = np.load(os.path.join(folder, "vectors.npy"), mmap_mode="r")
            with open(os.path.join(folder, "vectors.txt"), encoding="utf-8") as f:
                self.row = {line.rstrip("\n"): i for i, line in enumerate(f)}

    def add(self, texts):
        """Computes the vectors that are missing. Returns how many."""
        new = sorted({t for t in texts if t not in self.row})
        if not new:
            return 0
        assert not any("\n" in t for t in new)
        found = embed(new, self.model, self.tokenizer)
        table = np.concatenate([np.asarray(self.table), found])
        for t in new:
            self.row[t] = len(self.row)
        os.makedirs(self.folder, exist_ok=True)
        np.save(os.path.join(self.folder, "new.npy"), table)
        with open(os.path.join(self.folder, "vectors.txt"), "w", encoding="utf-8") as f:
            f.writelines(t + "\n" for t in self.row)
        os.replace(os.path.join(self.folder, "new.npy"), os.path.join(self.folder, "vectors.npy"))
        self.table = np.load(os.path.join(self.folder, "vectors.npy"), mmap_mode="r")
        return len(new)

    def of(self, texts):
        return np.asarray(self.table[[self.row[t] for t in texts]], dtype=np.float32)

    def alike(self, a, b):
        """How alike two texts are, from about 0 to 1."""
        return float(self.of([a])[0] @ self.of([b])[0])
