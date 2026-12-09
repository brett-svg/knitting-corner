import { notFound } from "next/navigation";
import Link from "next/link";
import { getPatterns, getProject, getYarns } from "@/lib/data";
import { ProjectEditor } from "@/components/ProjectEditor";
import { ProjectDetailsForm } from "@/components/ProjectDetailsForm";
import { RowCounter } from "@/components/RowCounter";
import { UseUpYarn } from "@/components/UseUpYarn";
import { ProjectAllocationEditor } from "@/components/ProjectAllocationEditor";
import { ColorPreview } from "@/components/ColorPreview";
import { formatDay, projectBackground } from "@/lib/wording";

export const dynamic = "force-dynamic";

export default async function ProjectDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const [project, yarns, patterns] = await Promise.all([
    getProject(id),
    getYarns(),
    getPatterns(),
  ]);
  if (!project) notFound();

  const matchingPattern = patterns.find((p) => p.id === project.patternId);
  const patternWeight = matchingPattern?.yarnWeight ?? null;
  const requiredYardage = matchingPattern?.requiredYardage ?? null;

  const allocated = yarns.filter((y) => project.yarnIds.includes(y.id));

  return (
    <div className="space-y-10">
      <div
        className="aspect-[16/6] w-full overflow-hidden rounded-2xl"
        style={{ background: projectBackground(project) }}
      />

      <header className="flex flex-wrap items-end justify-between gap-4">
        <div>
          {matchingPattern && (
            <Link
              href={`/patterns/${matchingPattern.id}`}
              className="text-xs uppercase tracking-[0.18em] text-muted hover:text-ink"
            >
              {matchingPattern.name}
            </Link>
          )}
          <h1 className="mt-1 font-display text-4xl tracking-tight md:text-5xl">
            {project.name}
          </h1>
          {(project.recipient || project.giftDate) && (
            <p className="mt-2 text-sm text-muted">
              {project.recipient && (
                <>
                  For <span className="text-ink">{project.recipient}</span>
                </>
              )}
              {project.recipient && project.giftDate && " · "}
              {project.giftDate && (
                <>
                  needed by <span className="text-ink">{formatDay(project.giftDate)}</span>
                </>
              )}
            </p>
          )}
        </div>
        <Link href="/projects" className="btn-ghost">
          ← All projects
        </Link>
      </header>

      <ProjectEditor project={project} />

      {project.status === "Completed" && allocated.length > 0 && !project.yarnUsed && (
        <UseUpYarn projectId={project.id} yarns={allocated} />
      )}

      {project.status !== "Completed" && <RowCounter projectId={project.id} initial={project.rowCount ?? 0} />}

      {(project.notes || project.finishedAt) && (
        <section className="card space-y-2 p-6">
          {project.finishedAt && (
            <p className="text-sm text-muted">
              Finished <span className="text-ink">{formatDay(project.finishedAt)}</span>
            </p>
          )}
          {project.notes && <p className="whitespace-pre-wrap text-ink">{project.notes}</p>}
        </section>
      )}

      <ProjectDetailsForm project={project} patterns={patterns} />

      <ProjectAllocationEditor
        project={project}
        allYarns={yarns}
        patternWeight={patternWeight}
        requiredYardage={requiredYardage}
      />

      <ColorPreview allocated={allocated} stash={yarns} />
    </div>
  );
}
