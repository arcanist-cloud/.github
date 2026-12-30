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

The deploy job stays in the caller. It still writes `.image.tag` in
[helm-charts](https://github.com/arcanist-cloud/helm-charts) from the `tag` output.

### Caller permissions and secrets

The calling workflow needs:

```yaml
permissions:
  id-token: write # GitHub App token and the ECR OIDC role
  contents: read  # checkout; the version tag is created with the CI App token
```

Pass organisation secrets with `secrets: inherit`. These two must exist, and each backend
repository must be allowed to read them:

| Secret | Used for |
|---|---|
| `ZOT_CI_USERNAME` | HTTP basic auth user for `registry.arcanist.xyz` |
| `ZOT_CI_PASSWORD` | HTTP basic auth password for `registry.arcanist.xyz` |

If `push_zot` is true and either secret is empty, the job fails before it creates a version tag.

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
    secrets: inherit
  deploy:
    needs: [build]
    runs-on: [self-hosted, Linux, X64]
    steps:
      # unchanged: bump helm-charts/<app>/values-dev.yaml from the tag this workflow built
      - run: echo "deploy ${{ needs.build.outputs.image_tag }}"
```

`needs.build.outputs.tag` and `needs.build.outputs.image_tag` are the same `X.Y.Z` value, so a
deploy job that already reads `image_tag` does not need to change.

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

A repository that needs a non-default Dockerfile or build args:

```yaml
  build:
    needs: [test]
    uses: arcanist-cloud/.github/.github/workflows/build-push.yml@main
    secrets: inherit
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
