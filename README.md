# arcanist-cloud/.github

Shared GitHub Actions workflows and checks for the organisation. Each backend still owns its own
workflow file; the jobs that are the same everywhere live here and are called with `uses:`.

## Build and push a backend image

[`.github/workflows/build-push.yml`](.github/workflows/build-push.yml) builds one container image
and pushes that same build to both registries:

- Amazon ECR: `870219731426.dkr.ecr.us-east-1.amazonaws.com/<image>:<tag>`
- Zot: `registry.arcanist.xyz/<image>:<tag>`

The version tag is the existing patch bump: newest `X.Y.Z` tag plus one on the patch, or `1.0.0`
when the repository has no such tag. Prod promotion keeps reading those tags.

The deploy job can stay in the caller, or call
[`.github/workflows/deploy-helm-charts.yml`](.github/workflows/deploy-helm-charts.yml).
That workflow writes `.image.tag` in
[helm-charts](https://github.com/arcanist-cloud/helm-charts) from the `tag` output
only when the new tag is newer than the tag already on latest `main`.

### Caller permissions

The calling workflow needs:

```yaml
permissions:
  id-token: write # GitHub App token and the ECR OIDC role
  contents: read  # checkout; the version tag is created with the CI App token
```

Zot login does not use GitHub secrets. After the job assumes
`arn:aws:iam::870219731426:role/arcanist-iam-githubactions-ecr-20221105044235743700000001`
in `us-east-1`, it reads the SecureString `/k3s/zot/ci-password` from SSM Parameter Store and
logs in to `registry.arcanist.xyz` as user `ci`. That IAM role needs `ssm:GetParameter` on that
one parameter; the grant is a separate change in
[arcanist-cloud/infra](https://github.com/arcanist-cloud/infra).

Zot serves HTTPS with a Let's Encrypt certificate and htpasswd basic auth. Large layers are
accepted; the registry timeout is 600 seconds.

### Replace a backend's build job

Today each backend copy-pastes the ECR login, tag bump, and `docker build-push-action` steps.
After this workflow is on `main`, that job becomes a call. Example for a repository whose tests
run first:

```yaml
name: Docker Image CI
on:
  push:
    branches: ["main"]
permissions:
  id-token: write
  contents: read
jobs:
  test:
    uses: ./.github/workflows/test.yml
  build:
    needs: [test]
    uses: arcanist-cloud/.github/.github/workflows/build-push.yml@main
  deploy:
    needs: [build]
    permissions:
      id-token: write
      contents: read
    uses: arcanist-cloud/.github/.github/workflows/deploy-helm-charts.yml@main
    with:
      tag: ${{ needs.build.outputs.tag }}
```

`needs.build.outputs.tag` and `needs.build.outputs.image_tag` are the same `X.Y.Z` value, so a
deploy job that already reads `image_tag` can pass that output instead.

The deploy workflow writes `helm-charts/<app>/values-dev.yaml` only when that tag is
newer than the tag already on helm-charts `main`. A slower older build logs that it
skipped and exits successfully. `app` defaults to the calling repository name;
`values_file` defaults to `values-dev.yaml` (`solana-metrics` uses `values.yaml`).

### Inputs

| Input | Default | Meaning |
|---|---|---|
| `image` | repository name | Name of the image in each registry |
| `dockerfile` | `Dockerfile` | Path to the Dockerfile |
| `context` | `.` | Build context |
| `platforms` | `linux/amd64,linux/arm64` | Build platforms |
| `build_args` | empty | `KEY=VALUE` lines passed to the build |
| `target` | empty | Dockerfile target; empty means the last stage |
| `image_suffixes` | empty | Extra tags of **this same image**, as suffixes on the version |
| `push_zot` | `true` | Push to `registry.arcanist.xyz` |
| `push_ecr` | `true` | Push to Amazon ECR |
| `zot_username` | `ci` | Username for `registry.arcanist.xyz` |
| `zot_ssm_parameter` | `/k3s/zot/ci-password` | SSM SecureString with the Zot push password |

A repository that needs a non-default Dockerfile or build args:

```yaml
  build:
    needs: [test]
    uses: arcanist-cloud/.github/.github/workflows/build-push.yml@main
    with:
      dockerfile: docker/Dockerfile
      context: .
      build_args: |
        NODE_ENV=production
```

### arcanist-internal's claude-writer image

`image_suffixes` only adds more tags of the image this workflow built. arcanist-internal's
`:<tag>-claude-writer` image is a different Dockerfile target (`claude-writer`) and is
`linux/amd64` only, so that repository keeps a second job that uses the tag from this workflow
and does **not** bump the version again.

Until each backend switches over, its current build job keeps pushing to ECR only. A follow-up
pull request per app repository will replace that job with the call above.
