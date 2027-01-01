#!/usr/bin/env python3
"""Always-listening voice daemon: PipeWire -> WebRTC VAD -> whisper-server -> pi --mode rpc."""

from collections import deque
import io
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
import wave

import webrtcvad

SAMPLE_RATE = 16000
FRAME_MS = 30
FRAME_BYTES = int(SAMPLE_RATE * 2 * FRAME_MS / 1000)  # 960 bytes (s16le mono)

PRE_ROLL_FRAMES = 10      # 300 ms
START_SPEECH_FRAMES = 3   # 90 ms
END_SILENCE_FRAMES = 20   # 600 ms
MIN_SPEECH_FRAMES = 14    # 420 ms
MAX_UTTERANCE_FRAMES = 500  # 15 s

RECONNECT_INITIAL_DELAY = 1.0
RECONNECT_MAX_DELAY = 5.0
STABLE_STREAM_SECONDS = 5.0

WHISPER_URL = os.environ.get("PI_WHISPER_URL", "http://127.0.0.1:8178/inference")
PI_PROVIDER = os.environ.get("PI_VOICE_PROVIDER", "lmstudio")
PI_MODEL = os.environ.get("PI_VOICE_MODEL", "muse-glimmer-1.5-30b-chips-abliterated")
VAD_AGGRESSIVENESS = int(os.environ.get("PI_VAD_LEVEL", "2"))

WAKE_RE = re.compile(
    r"^[\s\"'.,!?-]*go\b[\s,.:;!?-]*(.*)$",
    re.IGNORECASE | re.DOTALL,
)

stop_event = threading.Event()


def log(msg: str) -> None:
    print(f"[pi-voice] {msg}", file=sys.stderr, flush=True)


def notify(title: str, body: str) -> None:
    body = body.strip()
    if not body:
        return
    if len(body) > 300:
        body = body[:297] + "..."
    try:
        subprocess.Popen(
            ["notify-send", "-a", "Pi", title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except OSError as exc:
        log(f"notify-send failed: {exc}")


def pcm_to_wav(pcm: bytes) -> bytes:
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm)
    return buf.getvalue()


def transcribe(pcm: bytes) -> str:
    wav_bytes = pcm_to_wav(pcm)
    boundary = f"----PiVoice{uuid.uuid4().hex}"
    parts = [
        (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="file"; filename="audio.wav"\r\n'
            f"Content-Type: audio/wav\r\n\r\n"
        ).encode("utf-8")
        + wav_bytes
        + b"\r\n",
        (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="temperature"\r\n\r\n'
            f"0.0\r\n"
        ).encode("utf-8"),
        (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="response_format"\r\n\r\n'
            f"json\r\n"
        ).encode("utf-8"),
        f"--{boundary}--\r\n".encode("utf-8"),
    ]
    body = b"".join(parts)
    req = urllib.request.Request(
        WHISPER_URL,
        data=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        payload = json.loads(resp.read().decode("utf-8"))
    return str(payload.get("text", "")).strip()


class PiRpcClient:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._proc: subprocess.Popen[bytes] | None = None
        self._busy = False
        self._req_counter = 0

    def start(self) -> None:
        with self._lock:
            if self._proc is not None and self._proc.poll() is None:
                return
            cmd = [
                "pi",
                "--mode",
                "rpc",
                "--no-session",
                "--provider",
                PI_PROVIDER,
                "--model",
                PI_MODEL,
            ]
            log(f"Starting Pi RPC: {' '.join(cmd)}")
            self._busy = False
            self._proc = subprocess.Popen(
                cmd,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=sys.stderr,
            )
            reader = threading.Thread(
                target=self._read_loop, args=(self._proc,), daemon=True
            )
            reader.start()

    def _send_unlocked(self, payload: dict) -> None:
        assert self._proc is not None and self._proc.stdin is not None
        line = (json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8")
        self._proc.stdin.write(line)
        self._proc.stdin.flush()

    def send_prompt(self, message: str) -> None:
        self.start()
        with self._lock:
            if self._proc is None or self._proc.poll() is not None:
                return
            self._req_counter += 1
            cmd: dict = {
                "id": f"voice-{self._req_counter}",
                "type": "prompt",
                "message": message,
            }
            if self._busy:
                cmd["streamingBehavior"] = "followUp"
            try:
                self._send_unlocked(cmd)
            except BrokenPipeError:
                log("Pi RPC stdin closed; will restart on next command")

    def _handle_event(self, proc: subprocess.Popen[bytes], event: dict) -> None:
        etype = event.get("type")
        if etype == "agent_start":
            with self._lock:
                self._busy = True
        elif etype == "agent_settled":
            with self._lock:
                self._busy = False
        elif etype == "extension_ui_request":
            method = event.get("method")
            if method == "notify":
                notify("Pi", str(event.get("message", "")))
            elif method in ("select", "confirm", "input", "editor"):
                req_id = event.get("id")
                if req_id:
                    with self._lock:
                        if self._proc is proc and proc.poll() is None:
                            try:
                                self._send_unlocked(
                                    {
                                        "type": "extension_ui_response",
                                        "id": req_id,
                                        "cancelled": True,
                                    }
                                )
                            except OSError:
                                pass
        elif etype == "message_end":
            msg = event.get("message") or {}
            if msg.get("role") == "assistant":
                content = msg.get("content")
                if isinstance(content, list):
                    texts = [
                        block.get("text", "")
                        for block in content
                        if isinstance(block, dict) and block.get("type") == "text"
                    ]
                    reply = "\n".join(t for t in texts if t).strip()
                    if reply:
                        notify("Pi", reply)
        elif etype == "response" and not event.get("success", True):
            log(f"Pi RPC error ({event.get('command')}): {event.get('error')}")

    def _read_loop(self, proc: subprocess.Popen[bytes]) -> None:
        assert proc.stdout is not None
        buf = bytearray()
        while True:
            chunk = proc.stdout.read1(4096) if hasattr(proc.stdout, "read1") else proc.stdout.read(1)
            if not chunk:
                break
            buf.extend(chunk)
            while True:
                idx = buf.find(b"\n")
                if idx == -1:
                    break
                raw = bytes(buf[:idx]).rstrip(b"\r")
                del buf[: idx + 1]
                if not raw:
                    continue
                try:
                    event = json.loads(raw.decode("utf-8"))
                except (UnicodeDecodeError, json.JSONDecodeError) as exc:
                    log(f"Malformed Pi RPC line: {exc}")
                    continue
                self._handle_event(proc, event)
        rc = proc.wait()
        log(f"Pi RPC exited with code {rc}")
        with self._lock:
            if self._proc is proc:
                self._proc = None
                self._busy = False

    def stop(self) -> None:
        with self._lock:
            proc = self._proc
            self._proc = None
        if proc is None:
            return
        try:
            if proc.stdin:
                proc.stdin.close()
            proc.wait(timeout=5)
        except Exception:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except Exception:
                proc.kill()


def handle_utterance(pcm: bytes, pi_client: PiRpcClient) -> None:
    t0 = time.monotonic()
    try:
        text = transcribe(pcm)
    except (urllib.error.URLError, TimeoutError, OSError, json.JSONDecodeError) as exc:
        log(f"Whisper error: {exc}")
        return
    elapsed_ms = int((time.monotonic() - t0) * 1000)
    if not text:
        return
    log(f"Heard ({elapsed_ms}ms): {text!r}")

    match = WAKE_RE.match(text)
    if not match:
        return
    command = match.group(1).strip()
    if not command:
        log("Wake word detected with empty command; ignoring")
        return
    log(f"Dispatching to Pi: {command!r}")
    pi_client.send_prompt(command)


def main() -> int:
    active_rec: list[subprocess.Popen[bytes] | None] = [None]

    def on_signal(_signum: int, _frame: object) -> None:
        stop_event.set()
        proc = active_rec[0]
        if proc is not None:
            try:
                proc.terminate()
            except OSError:
                pass

    signal.signal(signal.SIGTERM, on_signal)
    signal.signal(signal.SIGINT, on_signal)

    vad = webrtcvad.Vad(VAD_AGGRESSIVENESS)
    pi_client = PiRpcClient()
    pi_client.start()

    rec_cmd = [
        "pw-record",
        "--raw",
        "--format=s16",
        f"--rate={SAMPLE_RATE}",
        "--channels=1",
        f"--latency={FRAME_MS}ms",
        "-",
    ]
    exit_code = 0
    delay = RECONNECT_INITIAL_DELAY

    try:
        while not stop_event.is_set():
            log(f"Listening via: {' '.join(rec_cmd)}")
            started_at = time.monotonic()
            try:
                rec = subprocess.Popen(
                    rec_cmd,
                    stdout=subprocess.PIPE,
                    stderr=sys.stderr,
                )
            except OSError as exc:
                log(f"Failed to start pw-record: {exc}")
                exit_code = 1
                break

            active_rec[0] = rec
            assert rec.stdout is not None

            pre_roll: deque[bytes] = deque(maxlen=PRE_ROLL_FRAMES)
            in_speech = False
            speech_run = 0
            silence_run = 0
            speech_frames = 0
            utterance: list[bytes] = []

            try:
                while not stop_event.is_set():
                    frame = rec.stdout.read(FRAME_BYTES)
                    if len(frame) < FRAME_BYTES:
                        if not stop_event.is_set():
                            try:
                                rc = rec.wait(timeout=3)
                            except subprocess.TimeoutExpired:
                                rc = rec.poll()
                            log(f"pw-record exited with code {rc}")
                        break

                    is_speech = vad.is_speech(frame, SAMPLE_RATE)

                    if not in_speech:
                        pre_roll.append(frame)
                        if is_speech:
                            speech_run += 1
                            if speech_run >= START_SPEECH_FRAMES:
                                in_speech = True
                                utterance = list(pre_roll)
                                speech_frames = speech_run
                                silence_run = 0
                                speech_run = 0
                        else:
                            speech_run = 0
                    else:
                        utterance.append(frame)
                        if is_speech:
                            speech_frames += 1
                            silence_run = 0
                        else:
                            silence_run += 1

                        if silence_run >= END_SILENCE_FRAMES or len(utterance) >= MAX_UTTERANCE_FRAMES:
                            if speech_frames >= MIN_SPEECH_FRAMES:
                                pcm = b"".join(utterance)
                                threading.Thread(
                                    target=handle_utterance,
                                    args=(pcm, pi_client),
                                    daemon=True,
                                ).start()
                            in_speech = False
                            utterance = []
                            pre_roll.clear()
                            speech_frames = 0
                            silence_run = 0
                            speech_run = 0
            finally:
                active_rec[0] = None
                if rec.poll() is None:
                    try:
                        rec.terminate()
                        rec.wait(timeout=3)
                    except Exception:
                        try:
                            rec.kill()
                            rec.wait(timeout=3)
                        except Exception:
                            pass
                rec.stdout.close()

            if stop_event.is_set():
                break

            if time.monotonic() - started_at >= STABLE_STREAM_SECONDS:
                delay = RECONNECT_INITIAL_DELAY

            log(f"Retrying pw-record in {delay:.1f}s...")
            if stop_event.wait(delay):
                break
            delay = min(delay * 2, RECONNECT_MAX_DELAY)
    finally:
        log("Shutting down...")
        pi_client.stop()
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
