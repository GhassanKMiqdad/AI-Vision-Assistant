import type { Metadata } from "next";
import { titleFor } from "@/i18n/metadata";
import { Workspace } from "@/components/workspace/Workspace";

export function generateMetadata({ params }: PageProps<"/[locale]">): Promise<Metadata> {
  return titleFor(params, (t) => t.shell.nav.workspace);
}

export default function WorkspacePage() {
  return <Workspace />;
}
