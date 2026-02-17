# DnD Campaign Ingestion App

## Set OpenAI API Key

The app reads the OpenAI key from `OPENAI_API_KEY`.

Temporary (current shell only):

```bash
export OPENAI_API_KEY="sk-..."
```

Persistent for this project (recommended):

```bash
cp .env.example .env
# then edit .env and set OPENAI_API_KEY
```

If you use `.env`, load it before starting app processes:

```bash
set -a
source .env
set +a
```

Restart both Rails server and Resque worker after setting the key.

## Extraction Debug Output (Terminal)

Set:

```bash
export INGEST_DEBUG=1
```

Then start the worker and watch debug lines:

```bash
QUEUE=ingestion bundle exec rake resque:work
```

Every debug line is prefixed with `[INGEST_DEBUG]` so you can filter quickly:

```bash
QUEUE=ingestion bundle exec rake resque:work | rg INGEST_DEBUG
```

If `rg` is not installed:

```bash
QUEUE=ingestion bundle exec rake resque:work | grep INGEST_DEBUG
```

## OCR Dependencies

Real OCR now uses:
- `pdftoppm` (from `poppler`)
- `tesseract`

On macOS with Homebrew:

```bash
brew install poppler tesseract
```

Optional OCR settings:

```bash
export OCR_LANGUAGE=eng
export OCR_DPI=200
```

## Image Generation Settings

During ingestion, scene images are generated from extracted prompts when:
- `INGEST_GENERATE_IMAGES=true`
- `OPENAI_API_KEY` is set

Optional:

```bash
export OPENAI_IMAGE_MODEL=dall-e-3
export OPENAI_IMAGE_SIZE=1024x1024
export INGEST_GENERATE_IMAGES=true
```

## Run

```bash
bundle install
bin/rails db:create db:migrate
bin/rails server
```

In another terminal for ingestion jobs:

```bash
QUEUE=ingestion bundle exec rake resque:work
```

## Test

```bash
bin/rails spec
```
