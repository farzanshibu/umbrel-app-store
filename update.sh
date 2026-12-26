#!/usr/bin/env bash
# Points the app at the newest release of the fork. Run by .github/workflows/update.yml.
set -euo pipefail
cd "$(dirname "$0")/prism-server"

fork=farzanshibu/prism-download-manager image=ghcr.io/farzanshibu/prism-server
tag=$(gh api "repos/$fork/releases/latest" --jq .tag_name)
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "::error::Unexpected release name: $tag"; exit 1; }
version=${tag#v}

# The image is built apart from the release, and may come later.
if ! digest=$(docker buildx imagetools inspect "$image:$version" --format '{{.Manifest.Digest}}'); then
  echo "::warning::There is no image of $version yet."
  exit 0
fi
[[ $digest =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "::error::Unexpected digest: $digest"; exit 1; }

grep -q "@$digest" docker-compose.yml && { echo "Prism $version is up to date"; exit 0; }

# umbrelOS offers an update only for another version, so a new image of the same one counts up.
now=$(sed -nE 's/^version: "(.*)"/\1/p' umbrel-app.yml)
if [ "${now%-patch.*}" = "$version" ]; then
  patch=0
  [ "$now" = "$version" ] || patch=${now##*-patch.}
  shown=$version-patch.$((patch + 1))
else
  shown=$version
fi

sed -i.bak -E "s|(image: ).*|\1$image:$version@$digest|" docker-compose.yml
sed -i.bak -E "s|^version: .*|version: \"$shown\"|; s|(/releases/tag/)v[0-9.]+|\1$tag|" umbrel-app.yml
rm docker-compose.yml.bak umbrel-app.yml.bak
echo "Prism $shown, $digest"
