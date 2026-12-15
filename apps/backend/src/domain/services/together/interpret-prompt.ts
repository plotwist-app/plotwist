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
- references: movies the user named. If they said they already watched one, it must not appear in picks.
- picks: ${MAX_PICKS} varied films that fit the request, best fit first. Mix well-known and lesser-known titles, different decades and countries when it fits. Only real movies (no TV series), with their original or most common English title and release year.
- Never invent titles. If the request is vague, still return a sensible varied deck.`

const outputSchema = z.object({
  chips: z.array(z.string()),
  references: z.array(z.object({ title: z.string(), year: z.number().int() })),
  picks: z.array(z.object({ title: z.string(), year: z.number().int() })),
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

async function resolveMovie(
  ref: { title: string; year: number },
  language: Language
): Promise<TogetherPick | null> {
  try {
    const search = await tmdb.search.multi(ref.title, language)
    const results = (
      ((search as { results?: (MovieHit & { media_type?: string })[] })
        .results ?? []) as (MovieHit & { media_type?: string })[]
    ).filter(r => r.media_type === 'movie')
    if (results.length === 0) return null
    const sameYear = results.filter(
      r => r.release_date?.slice(0, 4) === String(ref.year)
    )
    const pool = sameYear.length > 0 ? sameYear : results.slice(0, 3)
    const match = pool.reduce((best, r) =>
      (r.vote_count ?? 0) > (best.vote_count ?? 0) ? r : best
    )
    return {
      tmdbId: match.id,
      title: match.title ?? match.original_title ?? ref.title,
      posterPath: match.poster_path ?? null,
      releaseDate: match.release_date || null,
    }
  } catch {
    return null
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

  const [references, picks] = await Promise.all([
    Promise.all(
      parsed.references.slice(0, 3).map(r => resolveMovie(r, language))
    ),
    Promise.all(
      parsed.picks.slice(0, MAX_PICKS).map(r => resolveMovie(r, language))
    ),
  ])

  const referenceIds = new Set(
    references.filter(Boolean).map(r => (r as TogetherPick).tmdbId)
  )
  const seen = new Set<number>()
  const deck = picks.filter((p): p is TogetherPick => {
    if (!p?.posterPath || referenceIds.has(p.tmdbId) || seen.has(p.tmdbId)) {
      return false
    }
    seen.add(p.tmdbId)
    return true
  })

  return {
    chips: parsed.chips.slice(0, 4),
    references: references.filter((r): r is TogetherPick => r !== null),
    picks: deck,
  }
}
