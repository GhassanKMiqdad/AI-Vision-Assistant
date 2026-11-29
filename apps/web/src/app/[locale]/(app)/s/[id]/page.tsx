import { SessionScreen } from "@/components/session/SessionScreen";

export default async function SessionPage({ params }: PageProps<"/[locale]/s/[id]">) {
  const { id } = await params;
  return <SessionScreen key={id} id={id} />;
}
