"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { Canvas, useFrame, useThree } from "@react-three/fiber";
import * as THREE from "three";
import { RoomEnvironment } from "three/examples/jsm/environments/RoomEnvironment.js";
import { BLADES, bladeShapes, openingRadius, type IrisState } from "@/lib/iris";
import type { IrisMotion, IrisPose } from "./useIrisMotion";

const R = 1 / 1.04; // blade outlines extend 4% past R; keep them inside the barrel at 1.0

interface Palette {
  blade: THREE.Color;
  edge: THREE.Color;
  barrel: THREE.Color;
  lumen: THREE.Color;
  danger: THREE.Color;
  well: THREE.Color;
}

function readPalette(): Palette {
  const cs = getComputedStyle(document.documentElement);
  const v = (name: string, fallback: string) => new THREE.Color(cs.getPropertyValue(name).trim().slice(0, 7) || fallback);
  return {
    blade: v("--c-raised", "#171B21"),
    edge: v("--c-text-secondary", "#A4ACB9"),
    barrel: v("--c-line-strong", "#5E6676"),
    lumen: v("--c-lumen", "#6FE3EE"),
    danger: v("--c-danger", "#FF7A7A"),
    well: v("--c-sunken", "#07080A"),
  };
}

function usePalette(): Palette {
  const [palette, setPalette] = useState<Palette>(readPalette);
  useEffect(() => {
    const obs = new MutationObserver(() => setPalette(readPalette()));
    obs.observe(document.documentElement, { attributes: true, attributeFilter: ["data-theme", "data-contrast"] });
    return () => obs.disconnect();
  }, []);
  return palette;
}

function Environment() {
  const get = useThree((s) => s.get);
  useEffect(() => {
    const { gl, scene } = get();
    const pmrem = new THREE.PMREMGenerator(gl);
    const env = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
    scene.environment = env;
    return () => {
      scene.environment = null;
      env.dispose();
      pmrem.dispose();
    };
  }, [get]);
  return null;
}

function Aperture({ motion, state, palette }: { motion: IrisMotion; state: IrisState; palette: Palette }) {
  const group = useRef<THREE.Group>(null);
  const pointer = useRef({ x: 0, y: 0 });
  const blades = useRef<(THREE.Mesh | null)[]>([]);
  const edges = useRef<(THREE.LineSegments | null)[]>([]);
  const drawn = useRef<IrisPose | null>(null);
  useEffect(() => {
    const parts = [blades.current, edges.current];
    return () => {
      parts.forEach((list) => list.forEach((o) => o?.geometry.dispose()));
      drawn.current = null;
    };
  }, []);

  const bladeMaterial = useMemo(
    () =>
      new THREE.MeshStandardMaterial({
        color: palette.blade,
        metalness: 0.92,
        roughness: 0.34,
        side: THREE.DoubleSide,
        depthTest: false,
        envMapIntensity: 0.9,
      }),
    [palette],
  );
  const edgeMaterial = useMemo(
    () => new THREE.LineBasicMaterial({ color: palette.edge, transparent: true, opacity: 0.55, depthTest: false }),
    [palette],
  );
  const barrelMaterial = useMemo(
    () =>
      new THREE.MeshStandardMaterial({
        color: palette.barrel,
        metalness: 0.75,
        roughness: 0.6,
        envMapIntensity: 0.4,
      }),
    [palette],
  );
  const ringMaterial = useMemo(
    () =>
      new THREE.MeshBasicMaterial({
        color: state === "error" ? palette.danger : palette.lumen,
        transparent: true,
        opacity: state === "analysing" ? 0.9 : 0,
        depthTest: false,
      }),
    [palette, state],
  );
  useEffect(
    () => () => {
      bladeMaterial.dispose();
      edgeMaterial.dispose();
      barrelMaterial.dispose();
      ringMaterial.dispose();
    },
    [bladeMaterial, edgeMaterial, barrelMaterial, ringMaterial],
  );

  const ticks = useMemo(() => {
    const pts: THREE.Vector3[] = [];
    const n = 84;
    for (let i = 0; i < n; i++) {
      const a = (i / n) * Math.PI * 2 + Math.PI / 2;
      const major = i % 12 === 0;
      pts.push(new THREE.Vector3(Math.cos(a) * 1.13, Math.sin(a) * 1.13, 0.01));
      pts.push(new THREE.Vector3(Math.cos(a) * (major ? 1.24 : 1.18), Math.sin(a) * (major ? 1.24 : 1.18), 0.01));
    }
    return new THREE.BufferGeometry().setFromPoints(pts);
  }, []);
  useEffect(() => () => ticks.dispose(), [ticks]);

  const scanRef = useRef<THREE.Mesh>(null);
  useFrame((st, delta) => {
    const pose = motion.current();
    if (drawn.current !== pose) {
      drawn.current = pose;
      scanRef.current?.scale.setScalar(openingRadius(pose.aperture, R));
      bladeShapes(pose.aperture, pose.rotation, R).forEach((s, i) => {
        const blade = blades.current[i];
        const edge = edges.current[i];
        if (!blade || !edge) return;
        // Screen y is down in the shared geometry; three's y is up.
        const shape = new THREE.Shape(s.outline.map((p) => new THREE.Vector2(p.x, -p.y)));
        const cx = s.outline.reduce((a, p) => a + p.x, 0);
        const cy = -s.outline.reduce((a, p) => a + p.y, 0);
        const mid = Math.atan2(cy, cx);
        blade.geometry.dispose();
        blade.geometry = new THREE.ShapeGeometry(shape, 6);
        blade.rotation.set(Math.sin(mid) * 0.16, -Math.cos(mid) * 0.16, 0);
        edge.geometry.dispose();
        edge.geometry = new THREE.BufferGeometry().setFromPoints([
          new THREE.Vector3(s.edge[0].x, -s.edge[0].y, 0.002),
          new THREE.Vector3(s.edge[1].x, -s.edge[1].y, 0.002),
        ]);
      });
    }
    pointer.current.x += (st.pointer.x - pointer.current.x) * Math.min(1, delta * 3);
    pointer.current.y += (st.pointer.y - pointer.current.y) * Math.min(1, delta * 3);
    if (group.current) {
      group.current.rotation.y = pointer.current.x * 0.22;
      group.current.rotation.x = -pointer.current.y * 0.18;
    }
    if (scanRef.current) scanRef.current.rotation.z -= delta * 3.9;
  });

  return (
    <group ref={group}>
      <mesh renderOrder={0}>
        <circleGeometry args={[1, 96]} />
        <meshBasicMaterial color={palette.well} depthTest={false} />
      </mesh>
      <mesh ref={scanRef} renderOrder={1} material={ringMaterial}>
        <ringGeometry args={[0.74, 0.78, 96, 1, 0, Math.PI * 1.55]} />
      </mesh>
      {Array.from({ length: BLADES + 1 }, (_, i) => (
        <group key={i} renderOrder={2 + i}>
          <mesh
            ref={(m) => void (blades.current[i] = m)}
            material={bladeMaterial}
            renderOrder={2 + i * 2}
          />
          <lineSegments ref={(l) => void (edges.current[i] = l)} material={edgeMaterial} renderOrder={3 + i * 2} />
        </group>
      ))}
      <mesh material={barrelMaterial} renderOrder={40}>
        <ringGeometry args={[0.995, 1.11, 160]} />
      </mesh>
      <lineSegments geometry={ticks} renderOrder={41}>
        <lineBasicMaterial color={palette.edge} transparent opacity={0.6} />
      </lineSegments>
    </group>
  );
}

export default function IrisGL({
  motion,
  state,
  onReady,
}: {
  motion: IrisMotion;
  state: IrisState;
  onReady: () => void;
}) {
  const palette = usePalette();
  return (
    <Canvas
      dpr={[1, 2]}
      gl={{ antialias: true, alpha: true, powerPreference: "low-power" }}
      camera={{ position: [0, 0, 4.9], fov: 29.5 }}
      onCreated={() => onReady()}
      aria-hidden="true"
      style={{ position: "absolute", inset: 0 }}
    >
      <Environment />
      <ambientLight intensity={0.35} />
      <directionalLight position={[-3, 3.2, 4]} intensity={2.4} />
      <directionalLight position={[3, -2, 2]} intensity={0.5} color={palette.lumen} />
      <Aperture motion={motion} state={state} palette={palette} />
    </Canvas>
  );
}
