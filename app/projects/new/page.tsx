import { getPatterns, getYarns } from "@/lib/data";
import { NewProjectForm } from "@/components/NewProjectForm";

export const dynamic = "force-dynamic";

// `?pattern=<id>` (from a pattern's "Start a project") starts with that pattern chosen and named.
export default async function NewProjectPage({
  searchParams,
}: {
  searchParams: Promise<{ pattern?: string }>;
}) {
  const [{ pattern }, patterns, yarns] = await Promise.all([searchParams, getPatterns(), getYarns()]);
  const start = patterns.find((p) => p.id === pattern);
  return <NewProjectForm patterns={patterns} yarns={yarns} initialPattern={start ?? null} />;
}
