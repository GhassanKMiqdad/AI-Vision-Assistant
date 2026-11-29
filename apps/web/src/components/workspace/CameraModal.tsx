"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { Dialog } from "@/components/ui/Dialog";
import { Button } from "@/components/ui/Button";
import { Viewfinder } from "@/components/stage/Viewfinder";
import styles from "./CameraModal.module.css";

type Phase = "starting" | "live" | "captured" | "denied" | "unavailable" | "failed";

/** Desktop capture via getUserMedia → canvas → JPEG Blob. */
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
  const [phase, setPhase] = useState<Phase>("starting");
  const [shot, setShot] = useState<{ blob: Blob; url: string } | null>(null);

  const stop = useCallback(() => {
    stream.current?.getTracks().forEach((tr) => tr.stop());
    stream.current = null;
  }, []);

  const start = useCallback(async () => {
    setPhase("starting");
    if (!navigator.mediaDevices?.getUserMedia) {
      setPhase("unavailable");
      return;
    }
    try {
      const s = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: { ideal: "environment" }, width: { ideal: 1920 }, height: { ideal: 1080 } },
        audio: false,
      });
      stream.current = s;
      if (video.current) {
        video.current.srcObject = s;
        await video.current.play().catch(() => {});
      }
      setPhase("live");
    } catch (e) {
      const name = e instanceof DOMException ? e.name : "";
      setPhase(
        name === "NotAllowedError" || name === "SecurityError"
          ? "denied"
          : name === "NotFoundError" || name === "OverconstrainedError"
            ? "unavailable"
            : "failed",
      );
    }
  }, []);

  useEffect(() => {
    if (!open) return;
    const id = window.setTimeout(() => void start(), 0);
    return () => {
      window.clearTimeout(id);
      stop();
    };
  }, [open, start, stop]);

  useEffect(() => () => {
    if (shot) URL.revokeObjectURL(shot.url);
  }, [shot]);

  const capture = () => {
    const v = video.current;
    if (!v || !v.videoWidth) return;
    const canvas = document.createElement("canvas");
    canvas.width = v.videoWidth;
    canvas.height = v.videoHeight;
    canvas.getContext("2d")?.drawImage(v, 0, 0);
    canvas.toBlob(
      (blob) => {
        if (!blob) return setPhase("failed");
        setShot({ blob, url: URL.createObjectURL(blob) });
        setPhase("captured");
      },
      "image/jpeg",
      0.92,
    );
  };

  const message =
    phase === "denied" ? t.camera.denied : phase === "unavailable" ? t.camera.unavailable : phase === "failed" ? t.camera.failed : null;

  return (
    <Dialog
      open={open}
      onClose={() => {
        stop();
        onClose();
      }}
      title={t.camera.title}
      eyebrow={t.camera.lede}
      size="l"
      actions={
        phase === "captured" && shot ? (
          <>
            <Button variant="quiet" icon="retry" onClick={() => { setShot(null); void start(); }}>
              {t.camera.retake}
            </Button>
            <Button
              variant="primary"
              icon="check"
              onClick={() => {
                stop();
                onCapture(new File([shot.blob], `capture-${Date.now()}.jpg`, { type: "image/jpeg" }));
              }}
            >
              {t.camera.use}
            </Button>
          </>
        ) : phase === "live" ? (
          <Button variant="primary" icon="camera" onClick={capture}>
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
        {(phase === "starting" || message) && (
          <p className={styles.status} role={message ? "alert" : "status"}>
            {message ?? t.camera.starting}
          </p>
        )}
      </Viewfinder>
    </Dialog>
  );
}
