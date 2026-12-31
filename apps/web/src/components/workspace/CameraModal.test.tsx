import { act, fireEvent, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { renderWithLocale } from "@/test/render";
import en from "@/i18n/en.json";
import { CameraModal } from "./CameraModal";

/**
 * R02: a fake navigator.mediaDevices whose getUserMedia resolves only when the test
 * says so, so permission prompts can "answer" after the dialog closed or unmounted.
 */
class FakeTrack {
  readyState: "live" | "ended" = "live";
  stop = vi.fn(() => {
    this.readyState = "ended";
  });
}
class FakeStream {
  tracks = [new FakeTrack(), new FakeTrack()];
  getTracks() {
    return this.tracks;
  }
}

interface Pending {
  resolve: () => FakeStream;
  reject: (name: string) => void;
}

let created: FakeStream[] = [];
let pending: Pending[] = [];
const original = Object.getOwnPropertyDescriptor(navigator, "mediaDevices");

function install() {
  created = [];
  pending = [];
  Object.defineProperty(navigator, "mediaDevices", {
    configurable: true,
    value: {
      getUserMedia: vi.fn(
        () =>
          new Promise<MediaStream>((res, rej) => {
            pending.push({
              resolve: () => {
                const s = new FakeStream();
                created.push(s);
                res(s as unknown as MediaStream);
                return s;
              },
              reject: (name) => rej(new DOMException("x", name)),
            });
          }),
      ),
    },
  });
}

const liveTracks = () => created.flatMap((s) => s.tracks).filter((t) => t.readyState === "live");
const allStopped = () => created.flatMap((s) => s.tracks).every((t) => t.stop.mock.calls.length > 0);

/** Let the deferred start (setTimeout 0) and promise continuations run. */
async function flush() {
  await act(async () => {
    vi.advanceTimersByTime(1);
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
  });
}

beforeEach(() => {
  vi.useFakeTimers();
  install();
  HTMLMediaElement.prototype.play = vi.fn(() => Promise.resolve());
  HTMLDialogElement.prototype.showModal = vi.fn(function (this: HTMLDialogElement) {
    this.setAttribute("open", "");
  });
  HTMLDialogElement.prototype.close = vi.fn(function (this: HTMLDialogElement) {
    this.removeAttribute("open");
  });
  Object.defineProperty(HTMLVideoElement.prototype, "videoWidth", { configurable: true, get: () => 640 });
  Object.defineProperty(HTMLVideoElement.prototype, "videoHeight", { configurable: true, get: () => 480 });
  HTMLCanvasElement.prototype.getContext = vi.fn(() => ({ drawImage: vi.fn() })) as never;
  HTMLCanvasElement.prototype.toBlob = vi.fn(function (cb: BlobCallback) {
    cb(new Blob(["jpeg"], { type: "image/jpeg" }));
  });
  URL.createObjectURL = vi.fn(() => "blob:still");
  URL.revokeObjectURL = vi.fn();
});

afterEach(() => {
  vi.useRealTimers();
  if (original) Object.defineProperty(navigator, "mediaDevices", original);
});

function setup(open = true) {
  const onClose = vi.fn();
  const onCapture = vi.fn();
  const view = renderWithLocale(<CameraModal open={open} onClose={onClose} onCapture={onCapture} />);
  const rerender = (o: boolean) => view.rerender(<CameraModal open={o} onClose={onClose} onCapture={onCapture} />);
  return { ...view, onClose, onCapture, rerender };
}

describe("CameraModal stream lifecycle (R02)", () => {
  it("stops a stream that is granted after the dialog closed", async () => {
    const { rerender } = setup();
    await flush();
    expect(pending).toHaveLength(1);
    rerender(false);
    await act(async () => {
      pending[0].resolve();
      await Promise.resolve();
    });
    await flush();
    expect(created).toHaveLength(1);
    expect(allStopped()).toBe(true);
    expect(liveTracks()).toHaveLength(0);
  });

  it("stops a stream that is granted after unmount (navigation)", async () => {
    const { unmount } = setup();
    await flush();
    unmount();
    await act(async () => {
      pending[0].resolve();
      await Promise.resolve();
    });
    expect(allStopped()).toBe(true);
    expect(liveTracks()).toHaveLength(0);
  });

  it("stops the live stream on close, and each previous stream on repeated retakes", async () => {
    const { rerender } = setup();
    await flush();
    await act(async () => {
      pending[0].resolve();
    });
    await flush();
    expect(liveTracks()).toHaveLength(2);

    for (let i = 1; i <= 3; i++) {
      fireEvent.click(screen.getByRole("button", { name: en.camera.capture }));
      await flush();
      // Capturing turns the camera off while the still is reviewed.
      expect(liveTracks()).toHaveLength(0);
      fireEvent.click(screen.getByRole("button", { name: en.camera.retake }));
      await flush();
      await act(async () => {
        pending[i].resolve();
      });
      await flush();
      expect(liveTracks()).toHaveLength(2);
    }
    expect(created).toHaveLength(4);
    rerender(false);
    await flush();
    expect(allStopped()).toBe(true);
    expect(liveTracks()).toHaveLength(0);
  });

  it("close and reopen while the first prompt is pending keeps only the newest stream", async () => {
    const { rerender } = setup();
    await flush();
    rerender(false);
    await flush();
    rerender(true);
    await flush();
    expect(pending).toHaveLength(2);
    // The newer request answers first, then the stale one arrives late.
    let fresh: FakeStream | undefined;
    await act(async () => {
      fresh = pending[1].resolve();
    });
    await flush();
    let stale: FakeStream | undefined;
    await act(async () => {
      stale = pending[0].resolve();
    });
    await flush();
    expect(stale!.tracks.every((tr) => tr.readyState === "ended")).toBe(true);
    expect(fresh!.tracks.every((tr) => tr.readyState === "live")).toBe(true);
    expect(liveTracks()).toHaveLength(2);
  });

  it("denied permission leaves nothing running and explains why", async () => {
    const { rerender } = setup();
    await flush();
    await act(async () => {
      pending[0].reject("NotAllowedError");
    });
    await flush();
    expect(screen.getByRole("alert")).toHaveTextContent(en.camera.denied);
    expect(created).toHaveLength(0);
    rerender(false);
    await flush();
    expect(liveTracks()).toHaveLength(0);
  });

  it("using the still stops the camera before handing the file over", async () => {
    const { onCapture } = setup();
    await flush();
    await act(async () => {
      pending[0].resolve();
    });
    await flush();
    fireEvent.click(screen.getByRole("button", { name: en.camera.capture }));
    await flush();
    fireEvent.click(screen.getByRole("button", { name: en.camera.use }));
    expect(onCapture).toHaveBeenCalledTimes(1);
    expect(onCapture.mock.calls[0][0]).toBeInstanceOf(File);
    expect(liveTracks()).toHaveLength(0);
  });
});
