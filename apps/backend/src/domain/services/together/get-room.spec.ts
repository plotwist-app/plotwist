import { describe, expect, it } from 'vitest'
import { TogetherRoomNotFoundError } from '@/domain/errors/together-room-not-found-error'
import { makeUser } from '@/test/factories/make-user'
import { makeUserItem } from '@/test/factories/make-user-item'
import { createTogetherRoomService } from './create-room'
import { getTogetherRoomService } from './get-room'
import { joinTogetherRoomService } from './join-room'

describe('get together room', () => {
  it('should return the room for guests without a token', async () => {
    const created = await createTogetherRoomService({
      displayName: 'Henrique',
    })
    if (!('room' in created)) throw new Error('expected room')

    const sut = await getTogetherRoomService({
      code: created.room.code,
    })

    expect(sut).toEqual(
      expect.objectContaining({
        me: null,
        participants: [expect.objectContaining({ displayName: 'Henrique' })],
        swipedIds: [],
      })
    )
  })

  it('should treat an invalid token as a guest instead of failing', async () => {
    const created = await createTogetherRoomService({
      displayName: 'Henrique',
    })
    if (!('room' in created)) throw new Error('expected room')

    const sut = await getTogetherRoomService({
      code: created.room.code,
      participantToken: 'a'.repeat(64),
    })

    expect(sut).toEqual(
      expect.objectContaining({
        me: null,
        participants: [expect.objectContaining({ displayName: 'Henrique' })],
      })
    )
  })

  it('should return the participant when the token matches', async () => {
    const created = await createTogetherRoomService({
      displayName: 'Henrique',
    })
    if (!('room' in created)) throw new Error('expected room')

    const sut = await getTogetherRoomService({
      code: created.room.code,
      participantToken: created.participantToken,
    })

    expect(sut).toEqual(
      expect.objectContaining({
        me: expect.objectContaining({
          id: created.participant.id,
          displayName: 'Henrique',
        }),
      })
    )
  })

  it('should share what members with an account watched and want', async () => {
    const host = await makeUser()
    const friend = await makeUser()
    await makeUserItem({ userId: host.id, tmdbId: 101, status: 'WATCHED' })
    await makeUserItem({ userId: host.id, tmdbId: 202, status: 'WATCHLIST' })
    await makeUserItem({ userId: friend.id, tmdbId: 202, status: 'WATCHLIST' })
    await makeUserItem({ userId: friend.id, tmdbId: 101, status: 'WATCHLIST' })
    await makeUserItem({
      userId: friend.id,
      tmdbId: 303,
      status: 'WATCHED',
      mediaType: 'TV_SHOW',
    })

    const created = await createTogetherRoomService({
      displayName: 'Henrique',
      hostUserId: host.id,
    })
    if (!('room' in created)) throw new Error('expected room')
    const joined = await joinTogetherRoomService({
      code: created.room.code,
      displayName: 'Teo',
      userId: friend.id,
    })
    if (!('participant' in joined)) throw new Error('expected participant')

    const sut = await getTogetherRoomService({
      code: created.room.code,
      participantToken: created.participantToken,
    })
    if (!('taste' in sut)) throw new Error('expected taste')

    expect(sut.taste.seen).toEqual([101])
    expect(sut.taste.wanted).toEqual([
      {
        tmdbId: 202,
        participantIds: expect.arrayContaining([
          created.participant.id,
          joined.participant.id,
        ]),
      },
    ])
  })

  it('should not find a missing room', async () => {
    const sut = await getTogetherRoomService({ code: 'ZZZZZZ' })
    expect(sut).toBeInstanceOf(TogetherRoomNotFoundError)
  })
})
