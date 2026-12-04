#!/usr/bin/env python3
"""Blue Line's voice: Mistral's Voxtral-4B-TTS (CC BY-NC 4.0: personal use only)
in int4 on the graphics card, with an Arabic voice (ar_male) and English ones.

Uses the model code of github.com/TheMHD1/voxtral-int4 (cloned by
scripts/blueline-voice-setup.sh, not part of Sunbird) with Sunbird's own loader:
that project loads the whole 8 GB model onto the card and then compresses it,
which a 6 GB card cannot hold (and a full card froze this desktop once). Here
the model is built empty, then each layer is read from disk, moved to the card
and compressed to int4 before the next one, under a hard memory cap: about
3.8 GB at the end, never much more on the way.

serve: stdin, one JSON a line: {"cmd": "say", "id", "text", "lang": "ar"|"en"}
  {"cmd": "stop"} {"cmd": "park"} (to main memory, answers {"t": "parked"}) {"cmd": "unload"} {"cmd": "quit"}
stdout: {"t": "ready"} {"t": "loading"} {"t": "loaded", "vram"} {"t": "pcm", "id",
  "pcm" (base64 s16le mono), "rate"} {"t": "end", "id", "chars"} {"t": "error", "msg"}
test TEXT [VOICE]: says TEXT into ~/.cache/sunbird/assistant/voxtral-test.wav
"""

import base64
import gc
import json
import os
import select
import sys
import threading
import time
from pathlib import Path

VOX = Path(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")) / "sunbird" / "voxtral"
VENV_PY = VOX / "venv" / "bin" / "python"
REPO = VOX / "voxtral-int4"
MODEL = VOX / "model"
CFG = Path(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")) / "sunbird" / "config.json"
# Quality (assistant.voiceQuality): "high" = the brain (backbone) compressed only to int8, near-lossless,
# about 4.3 GB; "standard" = int4 (HQQ, groups of 32), about 2.9 GB. Either way the big word table (0.8 GB,
# only looked up) stays in main memory, not on the card.
MODES = {"high": {"need": 4300, "cap": 5.0}, "standard": {"need": 3400, "cap": 3.9}}   # need: measured 2026-12-04 (own int8: ~4.1 GB with working room)
# The most the voice may use on the card, as nvidia-smi shows it (assistant.voiceMemory, GB; the user chose
# 4.9: with the desktop's ~0.7 GB that is 5.6 of 6, under their 5.7 limit). Room left over after int8 keeps
# the most important layers of the brain uncompressed, first and last ones first.
RESERVE_GB = 1.0         # kept free inside the budget for speaking (its working memory; measured ~0.9 GB)
UNLOAD_AFTER = 1800      # seconds without speaking: the model leaves the card
CACHE_FORMAT = 2         # the compressed copy kept in VOX/cache (bump when the build changes)


def ensure_venv():
    if Path(sys.prefix).resolve() != (VOX / "venv").resolve():
        if not VENV_PY.is_file():
            emit({"t": "error", "msg": "The voice is not set up yet: run scripts/blueline-voice-setup.sh"})
            sys.exit(3)
        os.execv(str(VENV_PY), [str(VENV_PY), *sys.argv])


_OUT = sys.stdout


def quiet_stdout():
    """Their code prints progress on stdout: our JSON keeps the real stdout, prints go to stderr.
    (Called after ensure_venv: an exec after the swap would start with stdout on stderr.)"""
    global _OUT
    _OUT = os.fdopen(os.dup(1), "w", buffering=1)
    os.dup2(2, 1)
    sys.stdout = sys.stderr


def log(msg):
    """One short line in the shell's log (stderr), so a silent answer can be traced."""
    print(time.strftime("%H:%M:%S ") + msg, file=sys.stderr, flush=True)


def emit(obj):
    _OUT.write(json.dumps(obj, ensure_ascii=False) + "\n")
    _OUT.flush()


def voices():
    try:
        with open(CFG) as f:
            a = json.load(f).get("assistant") or {}
    except (OSError, ValueError):
        a = {}
    return {"ar": a.get("voiceAr") or "ar_male", "en": a.get("voiceEn") or "neutral_female"}


def budget_gb():
    try:
        with open(CFG) as f:
            b = float((json.load(f).get("assistant") or {}).get("voiceMemory") or 4.9)
    except (OSError, ValueError, TypeError):
        b = 4.9
    return min(5.0, max(3.0, b))


def own_vram_gb():
    """What the card gives this process right now (driver context included), from nvidia-smi."""
    import subprocess
    try:
        out = subprocess.run(["nvidia-smi", "--query-compute-apps=pid,used_memory", "--format=csv,noheader,nounits"],
                             capture_output=True, text=True, timeout=5).stdout
        for line in out.splitlines():
            pid, mb = [x.strip() for x in line.split(",")[:2]]
            if int(pid) == os.getpid():
                return int(mb) / 1024
    except Exception:
        pass
    return 0.0


def quality():
    try:
        with open(CFG) as f:
            q = (json.load(f).get("assistant") or {}).get("voiceQuality")
    except (OSError, ValueError):
        q = None
    return q if q in MODES else "high"     # the best by default: the user heard it as more alive (2026-12-04)


def cpu_embedding(weight):
    """The text table kept in main memory: ids go there, the vectors come back to the card.
    (A module whose table is a plain attribute, so moving the model never takes it to the card.)"""
    import torch

    class CpuEmbedding(torch.nn.Module):
        def __init__(self, w):
            super().__init__()
            self.weight = w

        def forward(self, ids):
            return torch.nn.functional.embedding(ids.to("cpu"), self.weight).to(ids.device)
    return CpuEmbedding(weight)


# Differences from Mistral's official code (vLLM-Omni) found in the third-party one, fixed here (2026-12-04):
# codec ALiBi slopes were half (in load), codec QK norm eps 1e-2 instead of 1e-6, zero padding instead of
# replicate (input conv) / reflect (output projection), a stray [AUDIO] step before the first frame (which made
# them trim "garbled" first frames), a 150k-word tokenizer where the model knows 130,072 (some Arabic words
# became a junk token), their 3-step midpoint shortcut instead of the model's own 8-step decode, and a 10 kHz
# low-pass that dulled the voice.

def fix_codec(model):
    import torch.nn.functional as F
    from model import CodecQKNorm
    for m in model.codec.modules():
        if isinstance(m, CodecQKNorm):
            m.q_norm.eps = m.k_norm.eps = 1e-6

    def padded(conv, mode):
        def forward(x):
            pad = conv.kernel_size - 1
            m = mode if mode != "reflect" or x.shape[-1] > pad else "replicate"
            return F.conv1d(F.pad(x, (pad, 0), mode=m), conv.get_weight(), stride=conv.stride)
        conv.forward = forward
    padded(model.codec.input_conv, "replicate")
    padded(model.codec.output_proj, "reflect")


class Tokenizer:
    """Tekken as mistral_common reads it: only the first 130,072 words (the model's 131,072 minus 1,000 special)."""
    def __init__(self):
        import base64
        import tiktoken
        with open(MODEL / "tekken.json") as f:
            data = json.load(f)
        cfg = data["config"]
        self.special = cfg.get("default_num_special_tokens", 1000)
        n = cfg.get("default_vocab_size", 131072) - self.special
        ranks = {base64.b64decode(v["token_bytes"]): v["rank"] for v in data["vocab"][:n]}
        self.enc = tiktoken.Encoding(name="tekken", pat_str=cfg["pattern"], mergeable_ranks=ranks, special_tokens={})

    def encode(self, text):
        return [t + self.special for t in self.enc.encode(text, disallowed_special=())]


_MM1 = None


def _int8_mm1(x, q, scale):
    """One token times an int8 weight, fused by torch.compile (max-autotune) into one kernel that reads the
    int8 weight directly: ~6x faster than torchao's Int8Tensor (which widens the whole weight to bf16 for every
    product: the best voice spent 133 ms a frame there, 80 ms of speech)."""
    global _MM1
    if _MM1 is None:
        import torch
        _MM1 = torch.compile(lambda x, q, s: (x.float() @ q.float().t() * s).to(x.dtype),
                             mode="max-autotune-no-cudagraphs", dynamic=False)
    return _MM1(x, q, scale)


def _int8_linear_class():
    import torch

    class Int8Linear(torch.nn.Module):
        """A bias-free Linear as int8 weights with one scale per output row (symmetric)."""
        def __init__(self, out_f, in_f, device=None):
            super().__init__()
            self.out_f, self.in_f = out_f, in_f
            self.register_buffer("qweight", torch.empty(out_f, in_f, dtype=torch.int8, device=device))
            self.register_buffer("scale", torch.empty(1, out_f, dtype=torch.float32, device=device))

        @classmethod
        def of(cls, lin):
            w = lin.weight.detach().float()
            s = (w.abs().amax(dim=1) / 127).clamp(min=1e-8)
            m = cls(w.shape[0], w.shape[1], device=w.device)
            m.qweight = (w / s[:, None]).round().clamp(-127, 127).to(torch.int8)
            m.scale = s[None, :].contiguous()
            return m

        def forward(self, x):
            shape = x.shape
            x2 = x.reshape(-1, self.in_f)
            if x2.shape[0] == 1:
                y = _int8_mm1(x2, self.qweight, self.scale)
            else:                               # the prompt, once a sentence: plain widen-and-multiply
                y = (x2 @ self.qweight.to(x.dtype).t()) * self.scale.to(x.dtype)
            return y.reshape(*shape[:-1], self.out_f)
    return Int8Linear


def int8_block(block, shell=False):
    """Every Linear of a backbone block as Int8Linear (shell=True: empty, for a saved copy to fill)."""
    import torch
    Int8Linear = _int8_linear_class()
    for name, mod in list(block.named_modules()):
        if isinstance(mod, torch.nn.Linear):
            owner, _, attr = name.rpartition(".")
            parent = block.get_submodule(owner) if owner else block
            new = Int8Linear(mod.out_features, mod.in_features, device="meta") if shell else Int8Linear.of(mod)
            setattr(parent, attr, new)


class FastFrame:
    """The acoustic decode of one frame (the model's own: 8 steps, guidance 1.2) recorded once as a CUDA graph
    and replayed, like the official code does: run op by op it took ~86 ms a frame (80 ms of speech), mostly
    launching hundreds of tiny kernels; replayed, a few ms. The guided and unguided passes run as one batch of 2.
    Made again after the model comes back from main memory (its tensors move)."""

    def __init__(self, model):
        import torch
        self.model = model
        cfg = model.config
        self.ts = torch.linspace(0, 1, cfg.flow_steps).tolist()
        self.h = torch.zeros(1, cfg.dim, device="cuda", dtype=torch.bfloat16)
        side = torch.cuda.Stream()
        side.wait_stream(torch.cuda.current_stream())
        with torch.cuda.stream(side), torch.inference_mode():
            for _ in range(2):
                self._run()
        torch.cuda.current_stream().wait_stream(side)
        self.graph = torch.cuda.CUDAGraph()
        with torch.cuda.graph(self.graph), torch.inference_mode():
            self.codes, self.end = self._run()

    def _run(self):
        import torch
        ac, cfg, h = self.model.acoustic, self.model.config, self.h
        logits = ac.semantic_codebook_output(h)
        logits = torch.nan_to_num(logits, nan=-1e9)
        logits[:, 0] = -1e9
        logits[:, 8194:] = -1e9
        sem = logits.argmax(dim=-1).clamp(0, 8193)
        end = sem <= cfg.end_audio
        x = torch.randn(1, cfg.n_acoustic_codebooks, device=h.device) * cfg.sigma_max
        both = torch.cat([h, torch.zeros_like(h)])              # guided, unguided
        for i in range(len(self.ts) - 1):
            t, dt = self.ts[i], self.ts[i + 1] - self.ts[i]
            v = ac.predict_velocity(x.expand(2, -1), both, t)
            x = x + (cfg.cfg_alpha * v[0:1] + (1 - cfg.cfg_alpha) * v[1:2]) * dt
        x = torch.nan_to_num(x, nan=0.0, posinf=1.0, neginf=-1.0).clamp(-1, 1)
        acoustic = ((x + 1) / 2 * (cfg.fsq_levels - 1)).round().long().clamp(0, cfg.fsq_levels - 1) + cfg.special_count
        acoustic = torch.where(end.unsqueeze(1), torch.full_like(acoustic, cfg.empty_audio), acoustic)
        return torch.cat([sem.unsqueeze(1), acoustic], dim=1), end

    def __call__(self, h):
        self.h.copy_(h)
        self.graph.replay()
        return self.codes.clone(), self.end.clone()


def decode_codes(model, codes, chunk=96, ctx=48):
    """Codes (1, T, 37) to 24 kHz audio, a piece at a time: their codec builds full T x T attention masks, so a
    30 s answer needed ~300 MB more at once. Everything in it is causal and looks back at most ~20 frames, so
    each piece decoded with 48 frames before it gives the same audio, in a fixed amount of memory."""
    import numpy as np
    T = codes.shape[1]
    per = None
    out = []
    for s in range(0, T, chunk):
        a = max(0, s - ctx)
        wav = model.codec(codes[:, a:min(T, s + chunk)])[0].float().cpu().numpy()
        per = per or len(wav) // (min(T, s + chunk) - a)
        out.append(wav[(s - a) * per:])
    return np.concatenate(out)


def speak_stream(model, tok, text, voice, frame=None, stop=None, first=10, every=20, ctx=48):
    """Like speak(), but hands over 24 kHz audio as it is made: the first piece after `first` frames (0.8 s
    of speech), then every `every` frames, so the voice starts about a second after the sentence arrives
    instead of after all of it is made. Each piece is decoded with `ctx` frames before it (same audio)."""
    import numpy as np
    import torch
    config = model.config
    dev = torch.device("cuda")
    emb = torch.load(MODEL / "voice_embedding" / f"{voice}.pt", weights_only=True).to(dev, torch.bfloat16)
    ids = ([config.bos_id, config.begin_audio_id] + [config.audio_id] * emb.shape[0]
           + [config.inst_end_id] + tok.encode(text) + [config.inst_id, config.begin_audio_id])
    max_frames = min(900, 60 + len(text) * 2)
    codes, done, per = [], 0, None

    def piece(upto):
        nonlocal done, per
        a = max(0, done - ctx)
        wav = model.codec(torch.stack(codes[a:upto], dim=1))[0].float().cpu().numpy()
        per = per or len(wav) // (upto - a)
        out = np.clip(wav[(done - a) * per:], -1, 1)
        done = upto
        return out
    with torch.inference_mode():
        x = model.backbone.tok_embeddings(torch.tensor([ids], device=dev))
        x[0, 2:2 + emb.shape[0]] = emb
        model.backbone.setup_freqs(max_len=max_frames + len(ids) + 100, device=dev)
        hidden, caches = model.backbone(x)
        pos, h = len(ids), hidden[:, -1, :]
        for _ in range(max_frames):
            if stop is not None and stop.is_set():
                return
            c, end = frame(h) if frame else model.acoustic.decode_one_frame(h)
            if end.any():
                break
            codes.append(c)
            if len(codes) - done >= (first if done == 0 else every):
                yield piece(len(codes))
            hidden, caches = model.backbone(model.embed_audio_codes(c).unsqueeze(1), caches=caches, pos=pos)
            pos += 1
            h = hidden[:, -1, :]
        if len(codes) > done:
            yield piece(len(codes))


def speak(model, tok, text, voice, frame=None):
    """Text to 48 kHz float audio, the way the official code does it. frame: a FastFrame (else op by op)."""
    import numpy as np
    import torch
    from scipy.signal import resample_poly
    config = model.config
    dev = torch.device("cuda")
    emb = torch.load(MODEL / "voice_embedding" / f"{voice}.pt", weights_only=True).to(dev, torch.bfloat16)
    ids = ([config.bos_id, config.begin_audio_id] + [config.audio_id] * emb.shape[0]
           + [config.inst_end_id] + tok.encode(text) + [config.inst_id, config.begin_audio_id])
    max_frames = min(900, 60 + len(text) * 2)
    with torch.inference_mode():
        x = model.backbone.tok_embeddings(torch.tensor([ids], device=dev))
        x[0, 2:2 + emb.shape[0]] = emb
        model.backbone.setup_freqs(max_len=max_frames + len(ids) + 100, device=dev)
        hidden, caches = model.backbone(x)
        pos, h, codes = len(ids), hidden[:, -1, :], []      # the first frame comes from [BEGIN_AUDIO] itself
        for _ in range(max_frames):
            c, end = frame(h) if frame else model.acoustic.decode_one_frame(h)
            if end.any():
                break
            codes.append(c)
            hidden, caches = model.backbone(model.embed_audio_codes(c).unsqueeze(1), caches=caches, pos=pos)
            pos += 1
            h = hidden[:, -1, :]
        if not codes:
            return np.zeros(1, dtype=np.float32)
        audio = decode_codes(model, torch.stack(codes, dim=1))
    audio = resample_poly(audio, up=2, down=1).astype(np.float32)     # 24 -> 48 kHz, nothing else
    peak = float(np.abs(audio).max())
    return audio * (0.98 / peak) if peak > 0.98 else audio


class Voice:
    def __init__(self):
        self.model = None
        self.tok = None
        self.last = 0.0
        self.lock = threading.Lock()
        self.stop = threading.Event()
        self.full_layers = 0
        self.parked = False
        self.size_mb = 0
        self.frame = None

    def park(self):
        """Takes turns with hearing (the card can't hold both): the voice waits in main memory (~2 s out,
        ~1 s back) while the user talks."""
        with self.lock:
            if self.model is None or self.parked:
                return
            import torch
            self.frame = None                   # the graph points at where the model was on the card
            gc.collect()
            self.model.to("cpu")
            torch.cuda.empty_cache()
            self.parked = True
            log("parked in main memory")

    def _wait_free(self, mb, secs=10):
        """Hearing gives the card back right after it has written down what was said: wait for it a little."""
        import torch
        end = time.time() + secs
        while torch.cuda.mem_get_info()[0] / 2**20 < mb and time.time() < end:
            time.sleep(0.25)

    def load(self):
        if self.model is not None:
            if self.parked:
                import torch
                self._wait_free(self.size_mb + 400)
                self.model.to("cuda")
                self.parked = False
                log("back on the graphics card")
                emit({"t": "unparked"})
            return
        import torch
        self._wait_free(MODES[quality()]["need"])
        free, total = torch.cuda.mem_get_info()
        mode = quality()
        if free / 2**20 < MODES[mode]["need"] and mode == "high" and free / 2**20 >= MODES["standard"]["need"]:
            mode = "standard"                   # not enough room for the best: the lighter one, said so
            emit({"t": "notice", "msg": "Not enough graphics memory for the best voice quality: using the lighter one."})
        if free / 2**20 < MODES[mode]["need"]:
            raise RuntimeError(f"Not enough free graphics memory for the voice ({free / 2**20:.0f} MB free, "
                               f"{MODES[mode]['need']} MB needed): close something that uses the graphics card.")
        torch.cuda.init()
        torch.zeros(1, device="cuda")           # the driver's own share appears now: measure it
        ctx_gb = own_vram_gb() or 0.4
        # never past the user's limit for the whole card (5.7 of 6 GB), whatever else is using it now
        free_now, _ = torch.cuda.mem_get_info()
        others_gb = (total - free_now) / 2**30 - ctx_gb
        budget = min(budget_gb(), 5.7 - others_gb)
        alloc_cap = (budget - ctx_gb) if mode == "high" else MODES[mode]["cap"] - ctx_gb
        torch.cuda.set_per_process_memory_fraction(min(0.95, max(1.0, alloc_cap) * 2**30 / total))
        emit({"t": "loading", "quality": mode})
        from safetensors import safe_open
        from model import VoxtralTTS, VoxtralConfig, CodecAttention
        from load_model import _set_weight
        from torchao.quantization import quantize_, Int4WeightOnlyConfig, Int8WeightOnlyConfig
        if mode == "high":
            qcfg = Int8WeightOnlyConfig()
        else:
            from torchao.quantization.quantize_.workflows.int4.int4_packing_format import Int4PackingFormat
            algo = type(Int4WeightOnlyConfig().int4_choose_qparams_algorithm)["HQQ"]
            qcfg = Int4WeightOnlyConfig(group_size=32, int4_packing_format=Int4PackingFormat.TILE_PACKED_TO_4D,
                                        int4_choose_qparams_algorithm=algo)
        config = VoxtralConfig()
        with torch.device("meta"):              # no memory yet: 4 B parameters in float32 would be 16 GB of RAM
            model = VoxtralTTS(config)
        cache = VOX / "cache" / f"voice-{mode}.pt"
        if self._from_cache(model, cache):      # compressed once before: read straight onto the card
            self._ready(model, config, mode)
            return
        dev = torch.device("cuda")
        # the two small tables made in __init__, made again for real
        half = config.dim // 2
        import math
        model.acoustic.inv_freq = torch.exp(-math.log(10000.0) * torch.arange(half, dtype=torch.float32, device=dev) / half)
        for m in model.codec.modules():
            if isinstance(m, CodecAttention):
                m.alibi_slopes = torch.tensor([2.0 ** (-8.0 / m.n_heads * h) for h in range(m.n_heads)], device=dev)  # official: 1, r, r^2...

        # Their _set_weight does `param.data = tensor`, which a meta (empty) parameter refuses: while loading,
        # that assignment on an empty parameter puts a new real one in its place on the module that owns it.
        owner = {id(p): (m, n) for m in model.modules() for n, p in m.named_parameters(recurse=False)}
        tensor_data = torch.Tensor.data

        def data_get(self):
            return tensor_data.__get__(self)

        def data_set(self, value):
            if self.is_meta and id(self) in owner:
                m, n = owner.pop(id(self))
                setattr(m, n, torch.nn.Parameter(value, requires_grad=False))
            else:
                tensor_data.__set__(self, value)

        def put(k, t):
            _set_weight(model, k, t.to(dev, torch.bfloat16))

        torch.nn.Parameter.data = property(data_get, data_set)

        try:
            TEXT = "mm_audio_embeddings.tok_embeddings.weight"
            with safe_open(str(MODEL / "consolidated.safetensors"), framework="pt", device="cpu") as f:
                keys = list(f.keys())
                # the word table stays in main memory (only looked up, never multiplied)
                model.backbone.tok_embeddings = cpu_embedding(f.get_tensor(TEXT).to(torch.bfloat16))
                for k in keys:                      # the rest that isn't a backbone layer: on the card, bf16
                    if not k.startswith("layers.") and k != TEXT:
                        put(k, f.get_tensor(k))
                # How many layers can stay uncompressed (bf16) inside the budget, the rest int8 (or int4).
                n = config.n_layers
                per = sum(f.get_slice(k).get_shape()[0] * f.get_slice(k).get_shape()[1]
                          for k in keys if k.startswith("layers.0.") and k.endswith(".weight")
                          and len(f.get_slice(k).get_shape()) == 2)
                keep = set()
                if mode == "high":
                    base = torch.cuda.memory_allocated() / 2**30
                    room = alloc_cap - RESERVE_GB - base - n * per / 2**30          # after int8 everywhere
                    extra = per / 2**30                                             # bf16 instead of int8
                    order = [i for pair in zip(range(n), range(n - 1, -1, -1)) for i in pair]
                    for i in dict.fromkeys(order):
                        if room >= extra and len(keep) < n:
                            keep.add(i)
                            room -= extra
                for i in range(n):                  # each layer: onto the card, compressed (or kept), then the next
                    own_int8 = mode == "high" and i not in keep
                    if own_int8:                    # compressed in main memory first: only int8 goes to the card
                        int8_block(model.backbone.layers[i], shell=True)
                    for k in keys:
                        if not k.startswith(f"layers.{i}."):
                            continue
                        if own_int8 and k.endswith(".weight") and len(f.get_slice(k).get_shape()) == 2:
                            lin = model.backbone.layers[i].get_submodule(k[len(f"layers.{i}."):-len(".weight")])
                            w = f.get_tensor(k).float()
                            sc = (w.abs().amax(dim=1) / 127).clamp(min=1e-8)
                            lin.qweight = (w / sc[:, None]).round().clamp(-127, 127).to(torch.int8).to(dev)
                            lin.scale = sc[None, :].contiguous().to(dev)
                            del w
                        else:
                            put(k, f.get_tensor(k))
                    if i not in keep and not own_int8:
                        quantize_(model.backbone.layers[i], qcfg)
                    gc.collect()
                    torch.cuda.empty_cache()
                self.full_layers = len(keep)
        finally:
            del torch.nn.Parameter.data      # back to normal
        # A bias their model declares but the file doesn't have (semantic_codebook_output): zero, i.e. none.
        for name, p in list(model.named_parameters()):
            if p.is_meta and name.endswith(".bias"):
                m = model.get_submodule(name.rsplit(".", 1)[0])
                m.bias = torch.nn.Parameter(torch.zeros(p.shape, dtype=torch.bfloat16, device=dev), requires_grad=False)
        left = [n for n, p in list(model.named_parameters()) + list(model.named_buffers()) if p.is_meta]
        if left:
            raise RuntimeError("the voice model did not load fully: " + ", ".join(left[:5]))
        self._save_cache(model, cache)
        self._ready(model, config, mode)

    def _from_cache(self, model, cache):
        """The model as compressed on an earlier start (~4.4 GB, a few seconds instead of ~45)."""
        import torch
        if not cache.is_file() or cache.stat().st_mtime < (MODEL / "consolidated.safetensors").stat().st_mtime:
            return False
        try:
            saved = torch.load(cache, map_location="cpu", weights_only=False, mmap=True)
            if saved.get("format") != CACHE_FORMAT:
                return False
            model.backbone.tok_embeddings = cpu_embedding(saved["text"])
            for i, block in enumerate(model.backbone.layers):      # best quality: our own int8 layers
                if f"backbone.layers.{i}.attention.wq.qweight" in saved["state"]:
                    int8_block(block, shell=True)
            # Put each saved tensor in place as it is (load_state_dict copies, which int4 packed tensors refuse)
            for k, v in saved["state"].items():
                owner, _, name = k.rpartition(".")
                mod = model.get_submodule(owner) if owner else model
                v = v.to("cuda")
                if name in mod._parameters:
                    mod._parameters[name] = torch.nn.Parameter(v, requires_grad=False)
                elif name in mod._buffers:
                    mod._buffers[name] = v
                else:
                    setattr(mod, name, v)
            self.full_layers = saved.get("full_layers", 0)
            return True
        except Exception as e:
            print("voice: the saved copy could not be read, compressing again:", e, file=sys.stderr)
            return False

    def _save_cache(self, model, cache):
        import torch
        try:
            cache.parent.mkdir(parents=True, exist_ok=True)
            tmp = cache.with_suffix(".tmp")
            torch.save({"format": CACHE_FORMAT, "full_layers": self.full_layers, "text": model.backbone.tok_embeddings.weight,
                        "state": {k: v.detach().to("cpu") for k, v in model.state_dict().items()}}, tmp)
            os.replace(tmp, cache)
        except Exception as e:
            print("voice: could not keep a compressed copy:", e, file=sys.stderr)

    def _ready(self, model, config, mode):
        log(f"voice ready: {mode}")
        import torch
        left = [n for n, p in list(model.named_parameters()) + list(model.named_buffers()) if p.is_meta]
        if left:
            raise RuntimeError("the voice model did not load fully: " + ", ".join(left[:5]))
        fix_codec(model)
        model.eval()
        self.model = model
        self.tok = Tokenizer()
        if mode == "high":                      # compile the int8 product now (~6 s once; cached on disk after)
            with torch.inference_mode():
                model.backbone.setup_freqs(max_len=64, device=torch.device("cuda"))
                model.backbone(torch.zeros(1, 1, config.dim, device="cuda", dtype=torch.bfloat16))
        self.size_mb = torch.cuda.memory_allocated() / 2**20
        emit({"t": "loaded", "quality": mode, "full_layers": self.full_layers, "of": config.n_layers,
              "vram": round(own_vram_gb() or torch.cuda.memory_allocated() / 2**30, 2)})

    def unload(self):
        with self.lock:
            if self.model is None:
                return
            import torch
            self.model = None
            self.tok = None
            self.parked = False
            self.frame = None
            gc.collect()
            torch.cuda.empty_cache()

    def say(self, rid, text, lang):
        """Speaks text (one sentence or a few) as pcm chunks."""
        import numpy as np
        with self.lock:
            self.load()
            self.last = time.time()
            voice = voices().get(lang) or "neutral_female"
            if self.frame is None:
                try:
                    self.frame = FastFrame(self.model)
                except Exception as e:          # not on this card / torch: op by op, slower but the same
                    print("voice: no CUDA graph:", e, file=sys.stderr)
                    self.frame = False
            t0, first, secs = time.time(), None, 0.0
            log(f"say {rid} ({lang}, {len(text)} chars): {text[:40]}")
            for audio in speak_stream(self.model, self.tok, text, voice, self.frame or None, self.stop):
                if self.stop.is_set():
                    break
                first = first or time.time() - t0
                secs += len(audio) / 24000
                emit({"t": "pcm", "id": rid, "pcm": base64.b64encode((audio * 32767).astype("<i2").tobytes()).decode(),
                      "rate": 24000})
            log(f"said {rid}: {secs:.1f}s of speech, first sound after {first or 0:.1f}s, all in {time.time() - t0:.1f}s"
                + (" (stopped)" if self.stop.is_set() else ""))


def serve():
    v = Voice()
    queue = []
    cv = threading.Condition()
    emit({"t": "ready"})

    def worker():
        while True:
            with cv:
                while not queue:
                    if not cv.wait(60):
                        if v.model is not None and time.time() - v.last > UNLOAD_AFTER:
                            v.unload()
                job = queue.pop(0)
            if job is None:
                return
            if job.get("cmd") == "end":
                emit({"t": "end", "id": job["id"], "chars": job.get("chars", 0)})
                continue
            try:
                v.stop.clear()
                v.say(job["id"], job["text"], job.get("lang") or "en")
            except Exception as e:
                emit({"t": "error", "msg": f"{type(e).__name__}: {e}"})

    threading.Thread(target=worker, daemon=True).start()
    for line in sys.stdin:
        try:
            m = json.loads(line)
        except ValueError:
            continue
        cmd = m.get("cmd")
        if cmd != "say":
            log(f"cmd {cmd}" + (f" {m.get('id')}" if m.get("id") else ""))
        with cv:
            if cmd == "say" and str(m.get("text") or "").strip():
                queue.append(m)
            elif cmd == "end":
                queue.append(m)
            elif cmd == "stop":
                queue.clear()
                v.stop.set()
            elif cmd == "warm":                 # called with Super+B: be on the card by the time the answer comes
                def warm():
                    try:
                        with v.lock:
                            v.load()
                    except Exception as e:
                        emit({"t": "error", "msg": f"{type(e).__name__}: {e}"})
                threading.Thread(target=warm, daemon=True).start()
            elif cmd == "park":                 # the user is about to talk: make room for hearing
                queue.clear()
                v.stop.set()

                def park():
                    v.park()
                    emit({"t": "parked"})
                threading.Thread(target=park, daemon=True).start()
            elif cmd == "unload":
                queue.clear()
                v.stop.set()
                v.unload()
            elif cmd == "quit":
                queue.clear()
                queue.append(None)
                cv.notify()
                return
            cv.notify()


def test(text, voice=None):
    import wave
    v = Voice()
    chunks = []
    global emit

    def keep(obj):
        if obj.get("t") == "pcm":
            chunks.append(base64.b64decode(obj["pcm"]))
        else:
            print(obj, file=sys.stderr)
    emit = keep
    lang = "ar" if any("؀" <= c <= "ۿ" for c in text) else "en"
    t0 = time.time()
    v.say("test", text, lang)
    out = Path(os.path.expanduser("~/.cache/sunbird/assistant/voxtral-test.wav"))
    out.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(48000)
        w.writeframes(b"".join(chunks))
    import torch
    print(f"done in {time.time() - t0:.1f}s, peak VRAM {torch.cuda.max_memory_allocated() / 2**30:.2f} GB -> {out}",
          file=sys.stderr)


if __name__ == "__main__":
    os.environ.setdefault("PYTORCH_CUDA_ALLOC_CONF", "expandable_segments:True")   # less waste on a full card
    ensure_venv()
    quiet_stdout()
    sys.path.insert(0, str(REPO / "src"))   # their model code (say() imports it before load())
    if len(sys.argv) > 2 and sys.argv[1] == "test":
        test(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    else:
        serve()
