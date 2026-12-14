#!/usr/bin/env bash
# Uploads the sample org chart (supabase/seed/assets) to the LOCAL stack's assets bucket.
# seed.sql points THE Movie Club's org_chart_path at it. Never targets a hosted project:
# no --remote, and the script stops unless the CLI reports the local stack.
set -euo pipefail
cd "$(dirname "$0")/.."

object=clubs/c0000000-0000-4000-a000-000000000001/org-chart.png

target=$(supabase storage ls ss:/// --experimental --output-format json 2>/dev/null | jq -r '"\(.target.kind) \(.target.host)"')
case "$target" in
	'local 127.0.0.1' | 'local localhost') ;;
	*) echo "seed:assets: the Supabase CLI targets '$target', not the local stack. Nothing uploaded." >&2; exit 1 ;;
esac

# cp does not overwrite, so remove an earlier copy first (a missing one is fine).
supabase storage rm --experimental --yes "ss:///assets/$object" > /dev/null 2>&1 || true
supabase storage cp --experimental --content-type image/png "supabase/seed/assets/$object" "ss:///assets/$object"
