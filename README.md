# vitals-psp-sdk

The build environment for vitals' PSP port (`psp/` in [vitals](https://gitlab.com/nyirsh/vitals)) as
a Docker image: [pspdev](https://github.com/pspdev/pspdev)'s toolchain (GCC 15 for the Allegrex,
newlib, the PSPSDK and pspdev's packages) at a pinned release, on Ubuntu 26.04, with what vitals'
build adds to it: CMake, Ninja, git, GNU patch, Python and xxd.

pspdev's own image, `pspdev/pspdev`, is published for amd64 only, so on an Apple silicon Mac every
PSP build ran under emulation. pspdev does publish its toolchain prebuilt for both x86-64 and arm64
Linux, and this image is made from those archives: one tag, both architectures, native on either.

The image is about 1.1 GB, for `linux/amd64` and `linux/arm64`.

## Using it

```bash
docker pull nyirsh/vitals-psp-sdk:latest
```

or from GitHub or GitLab:

```bash
docker pull ghcr.io/nyirsh/vitals-psp-sdk:latest
```

```bash
docker pull registry.gitlab.com/nyirsh/vitals-psp-sdk:latest
```

vitals' `psp/Makefile` pins the image of one pspdev release (`pspdev-v20261203`) and pulls it the first
time it's needed (`make IMAGE=<tag>` for another). The toolchain is on the `PATH`, with
`PSPDEV` set:

```bash
docker run --rm -v "$PWD":/src -w /src nyirsh/vitals-psp-sdk psp-gcc --version
```

## Tags

| Tag                 | What it is                                                         |
| ------------------- | ------------------------------------------------------------------ |
| `latest`            | The default branch's newest build                                  |
| `pspdev-<release>`  | The newest build of that pspdev release (`PSPDEV_RELEASE` in the Dockerfile) |
| `sha-<commit>`      | The build of this repository's commit                              |
| `v1`, `v2`…         | A git tag                                                          |

Every tag holds both architectures. GitLab also keeps `sha-<commit>-amd64` and `-arm64`, the
per-architecture images the others are made from.

## What's here

- `Dockerfile`: two stages. The first downloads pspdev's archive for the architecture being built,
  checks its SHA-256 and unpacks it; it runs on the building machine's own architecture, since an
  archive unpacks the same anywhere. The second is Ubuntu 26.04 with the toolchain and the packages
  vitals' build and the toolchain's programs need; its last step checks that every program in the
  toolchain finds its libraries, so a missing one fails here rather than in vitals' build.
- `tools/update_pspdev.sh`: moves the Dockerfile to pspdev's latest release.
- `.gitlab-ci.yml`: GitLab CI, on the same self-hosted runners as
  [vitals-ps3-sdk](https://gitlab.com/nyirsh/vitals-ps3-sdk) (its `docs/self-hosted-runner.md` sets
  them up). It publishes to the project's container registry, and copies each image to Docker Hub
  and GitHub's registry (`ghcr.io`) when the project has their credentials.

Ubuntu 26.04 because pspdev's x86-64 archive needs glibc 2.42 (24.04 has 2.39); the arm64 archive,
built on 24.04, runs on it too.

## Moving to a newer pspdev release

`tools/update_pspdev.sh` sets `PSPDEV_RELEASE` and the two archives' `_SHA256` in the Dockerfile to the
latest release's. For another one, take them from its page
(`gh release view --repo pspdev/pspdev <release> --json assets` lists each asset's digest). Then
rebuild vitals' PSP modules and check that the default libssl still takes less memory than Sony's
(vitals' `shared/tools/memory_check.py psp`): it has very little room.

### On a schedule

The CI's `update-pspdev` job opens a merge request when pspdev has a newer release, about once a
month. It needs a token that can push a branch, and a schedule, in this project's GitLab:

1. **The token:** **Settings > Access tokens > Add new token**: role **Developer**, scope
   `write_repository` only. It expires (after a year at most): note the date, as the job fails from
   then on until the variable has a new one.
2. **The variable:** **Settings > CI/CD > Variables**: `PSPDEV_UPDATE_TOKEN`, **Masked and hidden**,
   with **Protect variable** on.
3. **The schedule:** **Build > Pipeline schedules > New schedule**: once a week, say
   `0 6 * * 1`, target branch `main` (the runner only takes protected branches). Its **Run** button
   tries it right away.

A merge request isn't built before it's merged, as the runner takes no jobs from other branches. To
try one first, check its branch out and build it locally. Merging it builds and publishes the image,
and moves `latest`. vitals stays on the release it pins until its own pin is moved.

Each release gets one merge request. To skip a release, close its merge request but keep the
branch; deleting the branch makes the next run open it again.

## When the CI runs

On a push to the default branch that changes the Dockerfile or the CI file; on a `v*` tag; and by
hand (Build > Pipelines > Run pipeline). On a pipeline schedule it builds nothing, and only looks for a
newer pspdev release (above).

## Building it locally

```bash
docker build -t vitals-psp-sdk .
```

or one architecture: `docker build --platform linux/amd64 -t vitals-psp-sdk:amd64 .`
