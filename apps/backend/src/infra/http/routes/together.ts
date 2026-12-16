import type { FastifyInstance, FastifyRequest } from 'fastify'
import type { ZodTypeProvider } from 'fastify-type-provider-zod'
import {
  createTogetherRoomController,
  createTogetherSwipeController,
  getTogetherMatchesController,
  getTogetherRoomController,
  interpretTogetherPromptController,
  joinTogetherRoomController,
} from '../controllers/together-controller'
import { verifyOptionalJwt } from '../middlewares/verify-optional-jwt'
import {
  createTogetherRoomBodySchema,
  createTogetherSwipeBodySchema,
  createTogetherSwipeResponseSchema,
  getTogetherMatchesResponseSchema,
  getTogetherRoomResponseSchema,
  interpretTogetherPromptBodySchema,
  interpretTogetherPromptResponseSchema,
  joinTogetherRoomBodySchema,
  togetherCodeParamsSchema,
  togetherSessionResponseSchema,
} from '../schemas/together'

const TAGS = ['Together']

// Railway's edge sets X-Real-IP to the caller's address; without it (local
// dev, or another host) fall back to the socket address.
function clientIp(request: FastifyRequest) {
  const realIp = request.headers['x-real-ip']
  const value = Array.isArray(realIp) ? realIp[0] : realIp
  return value?.split(',')[0]?.trim() || request.ip
}

export async function togetherRoutes(app: FastifyInstance) {
  app.after(() =>
    app.withTypeProvider<ZodTypeProvider>().route({
      method: 'POST',
      url: '/together/interpret',
      config: {
        rateLimit: {
          max: 20,
          timeWindow: '1 hour',
          keyGenerator: clientIp,
        },
      },
      schema: {
        description:
          'Turn a free-text description into a Together deck (Claude)',
        tags: TAGS,
        body: interpretTogetherPromptBodySchema,
        response: interpretTogetherPromptResponseSchema,
        operationId: 'interpretTogetherPrompt',
      },
      handler: interpretTogetherPromptController,
    })
  )

  app.after(() =>
    app.withTypeProvider<ZodTypeProvider>().route({
      method: 'POST',
      url: '/together/rooms',
      onRequest: [verifyOptionalJwt],
      schema: {
        description: 'Create a Together room',
        tags: TAGS,
        body: createTogetherRoomBodySchema,
        response: togetherSessionResponseSchema,
        operationId: 'createTogetherRoom',
      },
      handler: createTogetherRoomController,
    })
  )

  app.after(() =>
    app.withTypeProvider<ZodTypeProvider>().route({
      method: 'GET',
      url: '/together/rooms/:code',
      schema: {
        description: 'Get a Together room',
        tags: TAGS,
        params: togetherCodeParamsSchema,
        response: getTogetherRoomResponseSchema,
        operationId: 'getTogetherRoom',
      },
      handler: getTogetherRoomController,
    })
  )

  app.after(() =>
    app.withTypeProvider<ZodTypeProvider>().route({
      method: 'POST',
      url: '/together/rooms/:code/join',
      onRequest: [verifyOptionalJwt],
      schema: {
        description: 'Join a Together room',
        tags: TAGS,
        params: togetherCodeParamsSchema,
        body: joinTogetherRoomBodySchema,
        response: togetherSessionResponseSchema,
        operationId: 'joinTogetherRoom',
      },
      handler: joinTogetherRoomController,
    })
  )

  app.after(() =>
    app.withTypeProvider<ZodTypeProvider>().route({
      method: 'POST',
      url: '/together/rooms/:code/swipes',
      schema: {
        description: 'Record a Together swipe',
        tags: TAGS,
        params: togetherCodeParamsSchema,
        body: createTogetherSwipeBodySchema,
        response: createTogetherSwipeResponseSchema,
        operationId: 'createTogetherSwipe',
      },
      handler: createTogetherSwipeController,
    })
  )

  app.after(() =>
    app.withTypeProvider<ZodTypeProvider>().route({
      method: 'GET',
      url: '/together/rooms/:code/matches',
      schema: {
        description: 'List Together matches',
        tags: TAGS,
        params: togetherCodeParamsSchema,
        response: getTogetherMatchesResponseSchema,
        operationId: 'getTogetherMatches',
      },
      handler: getTogetherMatchesController,
    })
  )
}
