import https from 'node:https'
import Anthropic from '@anthropic-ai/sdk'
import { zodOutputFormat } from '@anthropic-ai/sdk/helpers/zod'
import type { Language } from '@plotwist_app/tmdb'
import { z } from 'zod'
import { config } from '@/config'
import { DomainError } from '@/domain/errors/domain-error'
import { tmdb } from '@/infra/adapters/tmdb'

const MODEL = 'claude-opus-5-5'
const MAX_PICKS = 24

const SYSTEM_PROMPT = `You help a group of friends pick a movie to watch together tonight.
They describe, in their own words, what they feel like watching. Turn that into a deck of real, released feature films they will swipe through.

Rules:
- chips: 2 to 4 very short labels (2-4 words each) that play back what you understood, written in the same language the user wrote in. If they named a movie as a reference, include a chip like "parecido com Parasita" / "like Parasite".
- references: feature films the user named, never TV series. Set everyoneWatched to true only when the text says the whole group has already seen it ("já vimos", "we've all seen it"). If one person saw it ("eu já vi", "Ana já viu"), or nobody said, it is false.
- picks: ${MAX_PICKS} varied films that fit the request, best fit first. Mix well-known and lesser-known titles, different decades and countries when it fits. Only real feature films, never TV series, each with its English title as listed on TMDB and its original release year. A reference whose everyoneWatched is true must not appear in picks; one whose everyoneWatched is false may, if it fits.
- askedForSeries: true when they asked for a TV series or show. Movies are all this app offers for now, so still pick films in that spirit.
- Never invent titles. If the request is vague, still return a sensible varied deck.`

const outputSchema = z.object({
  chips: z.array(z.string()),
  references: z.array(
    z.object({
      title: z.string(),
      year: z.number().int(),
      everyoneWatched: z.boolean(),
    })
  ),
  picks: z.array(z.object({ title: z.string(), year: z.number().int() })),
  askedForSeries: z.boolean(),
})

export class TogetherAIUnavailableError extends DomainError {
  constructor() {
    super('Describing in your own words is not available right now.', 503)
  }
}

export type TogetherPick = {
  tmdbId: number
  title: string
  posterPath: string | null
  releaseDate: string | null
}

type MovieHit = {
  id: number
  title?: string
  original_title?: string
  poster_path?: string | null
  release_date?: string
  vote_count?: number
}

let client: Anthropic | null = null
function anthropic() {
  const apiKey = config.intelligence.ANTHROPIC_API_KEY
  if (!apiKey) return null
  client ??= new Anthropic({ apiKey })
  return client
}

const agent = new https.Agent({ family: 4, keepAlive: true })

// The shared TMDB client only exposes multi search, which cannot filter by year.
function searchMovies(query: string, year?: number): Promise<MovieHit[]> {
  const params = new URLSearchParams({
    query,
    language: 'en-US',
    include_adult: 'false',
  })
  if (year) params.set('primary_release_year', String(year))
  return new Promise(resolve => {
    const req = https.get(
      `https://api.themoviedb.org/3/search/movie?${params}`,
      {
        agent,
        headers: {
          Authorization: `Bearer ${config.services.TMDB_ACCESS_TOKEN}`,
          Accept: 'application/json',
        },
      },
      res => {
        let body = ''
        res.on('data', chunk => {
          body += chunk
        })
        res.on('end', () => {
          try {
            resolve(JSON.parse(body).results ?? [])
          } catch {
            resolve([])
          }
        })
      }
    )
    req.on('error', () => resolve([]))
    req.setTimeout(8000, () => req.destroy())
  })
}

export function normalizeTitle(title: string) {
  return title
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/&/g, 'and')
    .replace(/[^a-z0-9\p{L}]+/gu, ' ')
    .replace(/^(the|a|an) /, '')
    .trim()
}

const yearOf = (hit: MovieHit) => Number(hit.release_date?.slice(0, 4))

// Only an exact title match within a year of Claude's answer counts. A movie
// that cannot be found that way is dropped rather than swapped for a lookalike.
export function pickMatch(
  ref: { title: string; year: number },
  hits: MovieHit[]
): MovieHit | null {
  const wanted = normalizeTitle(ref.title)
  const matches = hits.filter(
    hit =>
      (normalizeTitle(hit.title ?? '') === wanted ||
        normalizeTitle(hit.original_title ?? '') === wanted) &&
      Math.abs(yearOf(hit) - ref.year) <= 1
  )
  if (matches.length === 0) return null
  return matches.reduce((best, hit) => {
    const gap = Math.abs(yearOf(hit) - ref.year)
    const bestGap = Math.abs(yearOf(best) - ref.year)
    if (gap !== bestGap) return gap < bestGap ? hit : best
    return (hit.vote_count ?? 0) > (best.vote_count ?? 0) ? hit : best
  })
}

async function findMovie(ref: { title: string; year: number }) {
  const sameYear = await searchMovies(ref.title, ref.year)
  const exact = pickMatch(ref, sameYear)
  if (exact) return exact
  // TMDB matched an alternative title (e.g. Nausicaä is "Warriors of the
  // Wind" in English) and nothing else that year shares the name.
  if (sameYear.length === 1) return sameYear[0]
  // Release years differ between countries; try without the year filter.
  return pickMatch(ref, await searchMovies(ref.title))
}

async function resolvePick(ref: {
  title: string
  year: number
}): Promise<TogetherPick | null> {
  const hit = await findMovie(ref)
  if (!hit) return null
  return {
    tmdbId: hit.id,
    title: hit.title ?? ref.title,
    posterPath: hit.poster_path ?? null,
    releaseDate: hit.release_date || null,
  }
}

// References are shown on screen, so they carry the localized title and poster.
async function resolveReference(
  ref: { title: string; year: number },
  language: Language
): Promise<TogetherPick | null> {
  const hit = await findMovie(ref)
  if (!hit) return null
  try {
    const details = await tmdb.movies.details(hit.id, language)
    return {
      tmdbId: hit.id,
      title: details.title ?? hit.title ?? ref.title,
      posterPath: details.poster_path ?? hit.poster_path ?? null,
      releaseDate: details.release_date || hit.release_date || null,
    }
  } catch {
    return {
      tmdbId: hit.id,
      title: hit.title ?? ref.title,
      posterPath: hit.poster_path ?? null,
      releaseDate: hit.release_date || null,
    }
  }
}

export async function interpretTogetherPromptService({
  text,
  language,
}: {
  text: string
  language: Language
}) {
  const ai = anthropic()
  if (!ai) return new TogetherAIUnavailableError()

  let parsed: z.infer<typeof outputSchema> | null = null
  try {
    const response = await ai.messages.parse({
      model: MODEL,
      max_tokens: 16000,
      output_config: { effort: 'low', format: zodOutputFormat(outputSchema) },
      system: SYSTEM_PROMPT,
      messages: [{ role: 'user', content: text }],
    })
    if (response.stop_reason === 'refusal') {
      return new TogetherAIUnavailableError()
    }
    parsed = response.parsed_output ?? null
  } catch {
    return new TogetherAIUnavailableError()
  }
  if (!parsed) return new TogetherAIUnavailableError()

  const named = parsed.references.slice(0, 3)
  const [references, picks] = await Promise.all([
    Promise.all(named.map(r => resolveReference(r, language))),
    Promise.all(parsed.picks.slice(0, MAX_PICKS).map(resolvePick)),
  ])

  const resolvedReferences = references.flatMap((r, i) =>
    r ? [{ ...r, excluded: named[i].everyoneWatched }] : []
  )
  const excludedIds = new Set(
    resolvedReferences.filter(r => r.excluded).map(r => r.tmdbId)
  )
  const seen = new Set<number>()
  const deck = picks.filter((p): p is TogetherPick => {
    if (!p?.posterPath || excludedIds.has(p.tmdbId) || seen.has(p.tmdbId)) {
      return false
    }
    seen.add(p.tmdbId)
    return true
  })

  return {
    chips: parsed.chips.slice(0, 4),
    references: resolvedReferences,
    picks: deck,
    askedForSeries: parsed.askedForSeries,
  }
}
