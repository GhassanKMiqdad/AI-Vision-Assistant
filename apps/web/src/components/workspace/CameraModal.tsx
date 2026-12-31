"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { Dialog } from "@/components/ui/Dialog";
import { Button } from "@/components/ui/Button";
import { Viewfinder } from "@/components/stage/Viewfinder";
import styles from "./CameraModal.module.css";

type Phase = "idle" | "starting" | "live" | "captured" | "denied" | "unavailable" | "failed";

function stopStream(s: MediaStream | null | undefined) {
  s?.getTracks().forEach((tr) => tr.stop());
}

/**
 * Desktop capture via getUserMedia → canvas → JPEG Blob.
 *
 * Stream ownership (R02): every getUserMedia call gets a request number. Only the
 * latest request of an open dialog may keep its stream; a stream that arrives for a
 * stale request (closed, unmounted, restarted) is stopped on arrival. Tracks are
 * stopped before every restart, on capture (camera light off while reviewing the
 * still), on close, on unmount and on failure.
 */
export function CameraModal({
  open,
  onClose,
  onCapture,
}: {
  open: boolean;
  onClose: () => void;
  onCapture: (file: File) => void;
}) {
  const { t } = useI18n();
  const video = useRef<HTMLVideoElement>(null);
  const stream = useRef<MediaStream | null>(null);
  const request = useRef(0);
  const live = useRef(false);
  const [phase, setPhase] = useState<Phase>("idle");
  const [shot, setShot] = useState<{ blob: Blob; url: string } | null>(null);

  const release = useCallback(() => {
    stopStream(stream.current);
    stream.current = null;
    if (video.current) video.current.srcObject = null;
  }, []);

  /** Invalidate any pending request and stop what is running. */
  const halt = useCallback(() => {
    request.current += 1;
    release();
  }, [release]);

  const start = useCallback(async () => {
    halt();
    const id = request.current;
    setPhase("starting");
    if (!navigator.mediaDevices?.getUserMedia) {
      setPhase("unavailable");
      return;
    }
    let s: MediaStream;
    try {
      s = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: { ideal: "environment" }, width: { ideal: 1920 }, height: { ideal: 1080 } },
        audio: false,
      });
    } catch (e) {
      if (id !== request.current || !live.current) return;
      const name = e instanceof DOMException || e instanceof Error ? e.name : "";
      setPhase(
        name === "NotAllowedError" || name === "SecurityError"
          ? "denied"
          : name === "NotFoundError" || name === "OverconstrainedError"
            ? "unavailable"
            : "failed",
      );
      return;
    }
    // Closed, unmounted or restarted while the permission prompt was up: never keep it.
    if (id !== request.current || !live.current) {
      stopStream(s);
      return;
    }
    stream.current = s;
    const v = video.current;
    if (v) {
      v.srcObject = s;
      try {
        await v.play();
      } catch {
        /* autoplay refusal: the muted inline video still shows frames */
      }
    }
    if (id !== request.current || !live.current) {
      // Halted during play(): halt() already stopped this stream.
      stopStream(s);
      return;
    }
    setPhase("live");
  }, [halt]);

  useEffect(() => {
    live.current = true;
    return () => {
      live.current = false;
      halt();
    };
  }, [halt]);

  useEffect(() => {
    if (!open) return;
    const id = window.setTimeout(() => void start(), 0);
    return () => {
      window.clearTimeout(id);
      halt();
      setPhase("idle");
      setShot(null);
    };
  }, [open, start, halt]);

  useEffect(
    () => () => {
      if (shot) URL.revokeObjectURL(shot.url);
    },
    [shot],
  );

  const capture = () => {
    const v = video.current;
    if (!v || !v.videoWidth) return;
    const canvas = document.createElement("canvas");
    canvas.width = v.videoWidth;
    canvas.height = v.videoHeight;
    canvas.getContext("2d")?.drawImage(v, 0, 0);
    canvas.toBlob(
      (blob) => {
        halt();
        if (!blob) return setPhase("failed");
        setShot({ blob, url: URL.createObjectURL(blob) });
        setPhase("captured");
      },
      "image/jpeg",
      0.92,
    );
  };

  const close = () => {
    halt();
    onClose();
  };

  const message =
    phase === "denied" ? t.camera.denied : phase === "unavailable" ? t.camera.unavailable : phase === "failed" ? t.camera.failed : null;

  return (
    <Dialog
      open={open}
      onClose={close}
      title={t.camera.title}
      eyebrow={t.camera.lede}
      size="l"
      actions={
        phase === "captured" && shot ? (
          <>
            <Button
              variant="quiet"
              icon="retry"
              onClick={() => {
                setShot(null);
                void start();
              }}
            >
              {t.camera.retake}
            </Button>
            <Button
              variant="primary"
              icon="check"
              onClick={() => {
                halt();
                onCapture(new File([shot.blob], `capture-${Date.now()}.jpg`, { type: "image/jpeg" }));
              }}
            >
              {t.camera.use}
            </Button>
          </>
        ) : phase === "live" ? (
          <Button variant="primary" icon="camera" onClick={capture} data-testid="camera-capture">
            {t.camera.capture}
          </Button>
        ) : message ? (
          <Button variant="quiet" icon="retry" onClick={() => void start()}>
            {t.common.retry}
          </Button>
        ) : null
      }
    >
      <Viewfinder className={styles.frame} active={phase === "live"}>
        {/* The live view and still are optical media: never mirrored. */}
        <video ref={video} className={styles.video} playsInline muted hidden={phase !== "live"} />
        {/* eslint-disable-next-line @next/next/no-img-element */}
        {shot && phase === "captured" && <img src={shot.url} alt="" className={styles.video} />}
        {(phase === "starting" || phase === "idle" || message) && (
          <p className={styles.status} role={message ? "alert" : "status"}>
            {message ?? t.camera.starting}
          </p>
        )}
      </Viewfinder>
    </Dialog>
  );
}
