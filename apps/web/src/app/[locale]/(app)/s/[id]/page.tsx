import type { Metadata } from "next";
import { titleFor } from "@/i18n/metadata";
import { SessionScreen } from "@/components/session/SessionScreen";

export function generateMetadata({ params }: PageProps<"/[locale]/s/[id]">): Promise<Metadata> {
  return titleFor(params, (t) => t.plate.label);
}

export default async function SessionPage({ params }: PageProps<"/[locale]/s/[id]">) {
  const { id } = await params;
  return <SessionScreen key={id} id={id} />;
}
