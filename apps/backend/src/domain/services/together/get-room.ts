import { TogetherRoomNotFoundError } from '@/domain/errors/together-room-not-found-error'
import {
  selectTogetherGroupTaste,
  selectTogetherParticipantByTokenHash,
  selectTogetherParticipantsByRoomId,
  selectTogetherRoomByCode,
  selectTogetherSwipeIdsByParticipant,
} from '@/infra/db/repositories/together-repository'
import { hashTogetherToken } from './together-token'

export async function getTogetherRoomService(input: {
  code: string
  participantToken?: string | null
}) {
  const room = await selectTogetherRoomByCode(input.code)
  if (!room) {
    return new TogetherRoomNotFoundError()
  }

  const participants = await selectTogetherParticipantsByRoomId(room.id)
  const emptySwipes = [] as { tmdbId: number; mediaType: string }[]
  const emptyTaste = { seen: [] as number[], wanted: [] as GroupWant[] }

  if (!input.participantToken) {
    return {
      room,
      participants,
      me: null,
      swipedIds: emptySwipes,
      taste: emptyTaste,
    }
  }

  const me = await selectTogetherParticipantByTokenHash(
    hashTogetherToken(input.participantToken)
  )
  if (!me || me.roomId !== room.id) {
    return {
      room,
      participants,
      me: null,
      swipedIds: emptySwipes,
      taste: emptyTaste,
    }
  }

  const swipedIds = await selectTogetherSwipeIdsByParticipant(me.id)
  const taste = await getGroupTaste(participants)

  return {
    room,
    participants,
    me: {
      id: me.id,
      displayName: me.displayName,
    },
    swipedIds,
    taste,
  }
}

type GroupWant = { tmdbId: number; participantIds: string[] }

/**
 * Movies people in the room with a Plotwist account have already watched,
 * and the ones on their watchlists, so a deck can skip the first and lead
 * with the second. Only room members get it, and only as TMDB ids.
 */
async function getGroupTaste(
  participants: { id: string; userId: string | null }[]
) {
  const byUser = new Map<string, string[]>()
  for (const p of participants) {
    if (!p.userId) continue
    byUser.set(p.userId, [...(byUser.get(p.userId) ?? []), p.id])
  }

  const rows = await selectTogetherGroupTaste([...byUser.keys()])
  const seen = new Set<number>()
  const wanted = new Map<number, Set<string>>()

  for (const row of rows) {
    if (row.status === 'WATCHED') {
      seen.add(row.tmdbId)
      continue
    }
    const ids = wanted.get(row.tmdbId) ?? new Set<string>()
    for (const id of byUser.get(row.userId) ?? []) ids.add(id)
    wanted.set(row.tmdbId, ids)
  }

  return {
    seen: [...seen],
    wanted: [...wanted]
      .filter(([tmdbId]) => !seen.has(tmdbId))
      .map(([tmdbId, ids]) => ({ tmdbId, participantIds: [...ids] }))
      .sort((a, b) => b.participantIds.length - a.participantIds.length),
  }
}
