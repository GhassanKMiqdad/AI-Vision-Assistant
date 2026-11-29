import type { Metadata } from "next";
import { titleFor } from "@/i18n/metadata";
import { Archive } from "@/components/archive/Archive";

export function generateMetadata({ params }: PageProps<"/[locale]/history">): Promise<Metadata> {
  return titleFor(params, (t) => t.archive.title);
}

export default function HistoryPage() {
  return <Archive />;
}
