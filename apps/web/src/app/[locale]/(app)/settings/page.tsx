import type { Metadata } from "next";
import { titleFor } from "@/i18n/metadata";
import { Settings } from "@/components/settings/Settings";

export function generateMetadata({ params }: PageProps<"/[locale]/settings">): Promise<Metadata> {
  return titleFor(params, (t) => t.settings.title);
}

export default function SettingsPage() {
  return <Settings />;
}
