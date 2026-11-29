# Releasing

A release is a tag. Pushing a `v*` tag runs [`.github/workflows/release.yml`](../.github/workflows/release.yml): it first proves the release path against a throwaway registry, then publishes `ghcr.io/<owner>/<repo>:<version>` with an SBOM, SLSA provenance, a keyless cosign signature and a GitHub attestation, and verifies all of them. The image is pushed by digest, with no tag; the tags (`X.Y.Z`, `X.Y` and `latest`, which `docker/metadata-action` adds by itself for a version that is not a pre-release such as `1.2.0-rc.1`) are added last, on that same digest, only once it has passed the checks (no Claude Code, no fixable critical vulnerability) and is signed and verified. A release that fails on the way leaves an untagged digest that nobody pulls by version. Then the workflow creates the GitHub Release of the tag itself, with signed assets (below). Nothing is published by a merge or a pull request.

> **Publishing has a switch.** The workflow builds and publishes only the `base` target: no Claude Code, no plugin ([PRODUCT-IMAGE.md](PRODUCT-IMAGE.md)); its acceptance job fails if `base` contains either. The publish job runs only when the repository variable `PUBLISH_IMAGE` is `true` (it is, since 2026-11-19, with Docker Hub as `pixan/agent-kernel`); set to anything else, a tag runs the acceptance job against a throwaway registry and publishes nothing.

## Docker Hub too (optional)

The same image, same digest, is also pushed to Docker Hub and signed there when these are set in the repository's **Settings → Secrets and variables → Actions**:

1. On Docker Hub, create a public repository, for example `NAMESPACE/agent-kernel`, and a personal access token with **Read & Write** on it.
2. Variable `DOCKERHUB_REPOSITORY` = `NAMESPACE/agent-kernel`.
3. Secrets `DOCKERHUB_USERNAME` (the Docker Hub user) and `DOCKERHUB_TOKEN` (that token, pasted only there).

Without the variable, only `ghcr.io` gets the image. GitHub's attestation is stored next to the `ghcr.io` copy; the cosign signature is on both, so `cosign verify docker.io/NAMESPACE/agent-kernel:1.1.0` with the same two flags as below works too.

## Cut a release

1. In a pull request, move "Unreleased" in [CHANGELOG.md](../CHANGELOG.md) under the new version, set the same version in the "Status" line of [README.md](../README.md) and of [THREAT-MODEL.md](THREAT-MODEL.md), and the supported release in [SECURITY.md](../SECURITY.md) ("now X.Y.x"). `tests/docs_test.sh` compares the four: the CHANGELOG, README, THREAT-MODEL and SECURITY.md. The number follows Semantic Versioning: a fix only, the third number; something new that keeps working as before (a variable, a setting), the second; a change that breaks an existing installation, the first.
2. Tag the merge commit and push the tag:

   ```bash
   git tag -s v1.1.0 -m "v1.1.0"   # use -a if you do not sign tags
   git push origin v1.1.0
   ```

   Push only the tag: do not make the GitHub Release by hand. The repository's releases are immutable: once published, neither the tag nor the assets can change, so a release published by hand could never take the signed assets, and the workflow stops with an error if it finds one. (1.0.0 and 1.1.0 were made by hand, with **Releases → Draft a new release**, a new tag on `main` and **Publish release**, so their tags are not signed; they, and 1.2.0, have no assets.) A draft release for a tag you already pushed is fine: the workflow attaches the assets to it and publishes it.

3. Watch the workflow. Without `PUBLISH_IMAGE` only the acceptance job runs; the publish and GitHub Release jobs show as skipped. A new package is **private** at first: after the first publish, make it public in the package settings (irreversible) and check it is linked to the repository.
4. Run the verification below once from a machine that has no trust in the workflow.

## Verify an image

```bash
cosign verify ghcr.io/OWNER/REPO:1.1.0 \
  --certificate-identity-regexp '^https://github.com/OWNER/REPO/\.github/workflows/release\.yml@refs/tags/v.+$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

gh attestation verify oci://ghcr.io/OWNER/REPO:1.1.0 --repo OWNER/REPO
docker buildx imagetools inspect ghcr.io/OWNER/REPO:1.1.0 --format '{{json .SBOM}}'
```

In production, pin the image by digest (`ghcr.io/OWNER/REPO@sha256:...`).

## The GitHub Release and its assets

From the first tag after 1.2.0, the last job of the workflow, after the image is published and verified, creates the GitHub Release of the tag (a pre-release when the version has a `-`) and attaches, before publishing it:

- `agent-kernel-X.Y.Z.digest.txt`: the published image by digest, one line per registry;
- `agent-kernel-X.Y.Z.digest.txt.sigstore.json`: that file signed with `cosign sign-blob`, keyless, with the same identity as the image (a Sigstore bundle: signature, certificate, transparency log entry);
- `agent-kernel-X.Y.Z.intoto.jsonl`: the image's SLSA provenance, the GitHub attestation the publish job made and verified, one Sigstore bundle per line.

This is what OpenSSF Scorecard's Signed-Releases check looks for (`*.sigstore.json` is a signature, `*.intoto.jsonl` is provenance). It is the only job that may write to the repository's contents, and it runs no code from the repository. To verify the assets, downloaded from the release:

```bash
cosign verify-blob agent-kernel-1.3.0.digest.txt \
  --bundle agent-kernel-1.3.0.digest.txt.sigstore.json \
  --certificate-identity-regexp '^https://github.com/OWNER/REPO/\.github/workflows/release\.yml@refs/tags/v.+$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

gh attestation verify oci://"$(head -1 agent-kernel-1.3.0.digest.txt)" --repo OWNER/REPO \
  --bundle agent-kernel-1.3.0.intoto.jsonl
```

## Notes

- The publish job builds again, so it does not trust the earlier checks: before signing, it checks the digest it pushed (no Claude Code, no fixable CRITICAL vulnerability). If either fails the job stops, and the pushed digest stays unsigned: it is not a release, and the verification below rejects it.
- Signatures and attestations are written to a public transparency log, so the workflow's identity is public. The repository is public.
- Do not publish a GitHub Release by hand: it would have no signed assets, and OpenSSF Scorecard's Signed-Releases check scores an unsigned release 0 (and no release with assets as inconclusive, as it does for 1.0.0 to 1.2.0). Only the workflow's release carries them.
- The acceptance job signs with a throwaway key and skips the transparency log, so it can run on every pull request. What only a tag exercises is the keyless identity and the attestation; the last step of the publish job verifies both.
