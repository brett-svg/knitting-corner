import Link from "next/link";
import { notFound } from "next/navigation";
import {
  getLocations,
  getPatterns,
  getProjectsUsingYarn,
  getYarn,
} from "@/lib/data";
import { YarnDetails } from "@/components/YarnDetails";
import { PatternCard } from "@/components/PatternCard";
import { RavelrySuggestions } from "@/components/RavelrySuggestions";
import { ravelrySuggestionsEnabled } from "@/lib/pattern-suggestions";
import { libraryMatches } from "@/lib/suggestions";
import { STATUS_LABEL, plural } from "@/lib/wording";

export const dynamic = "force-dynamic";

export default async function YarnDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const yarn = await getYarn(id);
  if (!yarn) notFound();
  const [projects, locations, patterns] = await Promise.all([
    getProjectsUsingYarn(id),
    getLocations(),
    getPatterns(),
  ]);

  // "What can I make?" — patterns this yarn could become
  const total = yarn.yardage * yarn.skeins;
  const possible = libraryMatches(patterns, yarn.weight, total);

  return (
    <div className="space-y-10">
      <div className="grid gap-6 md:grid-cols-[3fr_4fr]">
        <div
          className="relative aspect-square overflow-hidden rounded-3xl"
          style={!yarn.imageUrl ? { background: yarn.swatch } : undefined}
        >
          {yarn.imageUrl ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              src={yarn.imageUrl}
              alt={`${yarn.brand} ${yarn.colorway}`}
              className="h-full w-full object-cover"
            />
          ) : null}
          <div className="absolute left-4 top-4 flex gap-2">
            <span className="rounded-full bg-black/35 px-3 py-1 text-xs font-medium text-white backdrop-blur">
              {yarn.weight}
            </span>
            {yarn.reserved && (
              <span className="rounded-full bg-white/85 px-3 py-1 text-xs font-medium text-ink">
                Reserved
              </span>
            )}
          </div>
        </div>

        <YarnDetails yarn={yarn} locations={locations} />
      </div>

      <section>
        <p className="text-xs uppercase tracking-[0.18em] text-muted">
          What can I make?
        </p>
        <h2 className="mt-1 font-display text-3xl tracking-tight">
          {possible.length > 0 ? (
            <>
              {possible.length} pattern{possible.length === 1 ? "" : "s"} could{" "}
              <span className="italic text-grad">use this</span>
            </>
          ) : (
            <>
              No matches in your library{" "}
              <span className="italic text-grad">— yet</span>
            </>
          )}
        </h2>
        <h3 className="mt-5 text-xs font-medium uppercase tracking-[0.18em] text-muted">
          From your library
        </h3>
        {possible.length > 0 ? (
          <div className="mt-4 grid grid-cols-2 gap-4 md:grid-cols-3 lg:grid-cols-4">
            {possible.slice(0, 8).map((p) => (
              <PatternCard key={p.id} pattern={p} />
            ))}
          </div>
        ) : (
          <div className="card mt-4 flex flex-col items-center gap-2 py-10 text-center">
            <div className="h-10 w-10 rounded-full bg-grad-warm opacity-70" />
            <p className="max-w-sm text-sm text-muted">
              Add a pattern with weight {yarn.weight} or fewer than {total}{" "}
              required yards and it'll show up here.
            </p>
            <Link href="/patterns/new" className="btn-ghost mt-2">
              Add a pattern
            </Link>
          </div>
        )}

        {ravelrySuggestionsEnabled() && (
          <RavelrySuggestions
            endpoint={`/api/yarns/${yarn.id}/suggestions`}
            fallbackWeight={yarn.weight}
          />
        )}
      </section>

      {projects.length > 0 && (
        <section>
          <p className="text-xs uppercase tracking-[0.18em] text-muted">
            In use
          </p>
          <h2 className="mt-1 font-display text-3xl tracking-tight">
            Used in {plural(projects.length, "project")}
          </h2>
          <ul className="mt-4 grid gap-3 md:grid-cols-2">
            {projects.map((p) => (
              <li key={p.id}>
                <Link
                  href={`/projects/${p.id}`}
                  className="card flex items-center gap-4 p-4 transition hover:-translate-y-0.5 hover:shadow-glow"
                >
                  <span
                    className="h-12 w-12 shrink-0 rounded-xl"
                    style={{ background: p.hero }}
                  />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-display text-lg">
                      {p.name}
                    </span>
                    <span className="block truncate text-xs text-muted">
                      {[p.patternName, STATUS_LABEL[p.status], `${Math.round(p.progress * 100)}%`]
                        .filter(Boolean)
                        .join(" · ")}
                    </span>
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        </section>
      )}
    </div>
  );
}
