import { z } from 'zod'

export const config = {
  cloudflare: loadCloudFlareEnvs(),
  db: loadDatabaseEnvs(),
  app: loadAppEnvs(),
  services: loadServicesEnvs(),
  redis: loadRedisEnvs(),
  sharedUrls: {
    SHARED_URLS_COUNTER_KEY: 'plotwist:shared_urls:counter',
    SHARED_URLS_COUNTER_SALT: 14_000_000,
    SHARED_URLS_COUNTER_START_VAL: 14_000_000,
  },
  sqs: loadSQSEnvs(),
  sqsQueues: loadSQSQueues(),
  featureFlags: loadFeatureFlags(),
  myAnimeList: loadMALEnvs(),
  intelligence: loadAIEnvs(),
  google: loadGoogleEnvs(),
  monitors: loadMonitorsEnvs(),
  telemetry: loadTelemetryEnvs(),
}

function loadRedisEnvs() {
  const schema = z.object({
    REDIS_URL: z.string().url(),
  })

  return schema.parse(process.env)
}

function loadServicesEnvs() {
  const schema = z.object({
    RESEND_API_KEY: z.string().optional().default('re_123'),
    STRIPE_SECRET_KEY: z.string().optional().default(''),
    STRIPE_WEBHOOK_SECRET: z.string().optional().default(''),
    REVENUECAT_WEBHOOK_SECRET: z.string().optional().default(''),
    TMDB_ACCESS_TOKEN: z.string(),
  })

  return schema.parse(process.env)
}

function loadDatabaseEnvs() {
  const schema = z.object({
    DATABASE_URL: z.string(),
  })

  return schema.parse(process.env)
}

function loadAppEnvs() {
  const schema = z.object({
    APP_ENV: z.enum(['dev', 'test', 'production']).optional().default('dev'),
    CLIENT_URL: z.string(),
    TOGETHER_CLIENT_URL: z
      .string()
      .url()
      .transform(url => url.replace(/\/+$/, ''))
      .optional(),
    IOS_TOKEN: z.string().optional().default(''),
    PORT: z.coerce.number().default(3333),
    BASE_URL: z.string().default('http://localhost:3333'),
    JWT_SECRET: z.string(),
    RATE_LIMIT_MAX: z.coerce.number().optional().default(100),
    RATE_LIMIT_TIME_WINDOW_MS: z.coerce.number().optional().default(60_000),
  })

  return schema.parse(process.env)
}

function loadCloudFlareEnvs() {
  const schema = z.object({
    CLOUDFLARE_ACCESS_KEY_ID: z.string(),
    CLOUDFLARE_SECRET_ACCESS_KEY: z.string(),
    CLOUDFLARE_BUCKET: z.string(),
    CLOUDFLARE_ACCOUNT_ID: z.string(),
    CLOUDFLARE_PUBLIC_URL: z.string().url(),
  })

  return schema.parse(process.env)
}

function loadSQSEnvs() {
  const schema = z.object({
    AWS_REGION: z.string(),
    LOCALSTACK_ENDPOINT: z.string().url().optional(),
    AWS_ACCESS_KEY_ID: z.string(),
    AWS_SECRET_ACCESS_KEY: z.string(),
  })

  return schema.parse(process.env)
}

function loadSQSQueues() {
  const schema = z.object({
    IMPORT_MOVIES_QUEUE: z.string(),
    IMPORT_SERIES_QUEUE: z.string(),
  })

  return schema.parse(process.env)
}

function loadFeatureFlags() {
  const schema = z.object({
    ENABLE_IMPORT_MOVIES: z.string(),
    ENABLE_IMPORT_SERIES: z.string(),
    ENABLE_SQS: z.string(),
    ENABLE_CRON_JOBS: z.string().default('false'),
  })

  return schema.parse(process.env)
}

function loadMALEnvs() {
  const schema = z.object({
    MAL_CLIENT_ID: z.string(),
  })

  return schema.parse(process.env)
}

function loadAIEnvs() {
  const schema = z.object({
    OPENAI_API_KEY: z.string(),
    RECOMMENDATION_AI_PROVIDER: z.enum(['openAI', 'llama']).default('openAI'),
    ANTHROPIC_API_KEY: z.string().optional(),
    TOGETHER_AI_DAILY_LIMIT: z.coerce.number().int().positive().default(1000),
  })

  return schema.parse(process.env)
}

function loadGoogleEnvs() {
  const schema = z.object({
    GOOGLE_CLIENT_ID: z.string().optional(),
  })

  return schema.parse(process.env)
}

function loadMonitorsEnvs() {
  const schema = z.object({
    ENABLE_MONITORS: z.string().default('false'),
    MONITOR_CRON_TIME: z.string().default('0 0 * * *'),
  })

  return schema.parse(process.env)
}

function loadTelemetryEnvs() {
  const schema = z.object({
    OTEL_EXPORTER_OTLP_ENDPOINT: z.string().optional(),
    OTEL_EXPORTER_OTLP_HEADERS: z.string().optional(),
  })
  return schema.parse(process.env)
}
