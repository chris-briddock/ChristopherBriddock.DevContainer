# Dev Container

A Fedora 45 development container with common language runtimes and cloud tools. The container includes the Docker CLI and connects to the host Docker daemon through the mounted Docker socket; it does not run a separate Docker daemon.

## Included tools

- Docker CLI and Buildx
- Java 25 and Maven
- PHP 8.6 and Composer
- Go, Rust, and Node.js LTS via NVM
- TypeScript, Bun, Claude Code, and OpenCode
- Pre-installed agent skills for all agents: Ponytail (`DietrichGebert/ponytail`) and Taste Skill (`Leonxlnx/taste-skill`)
- .NET LTS and STS SDKs, plus PowerShell
- kubectl, GitHub CLI, AWS CLI, Azure CLI, and Google Cloud CLI

## Prerequisites

- Docker Engine installed and running on the host
- Visual Studio Code with the **Dev Containers** extension

## Configure the host Docker GID

**On a host with a fresh Docker installation, check the host's Docker group before building the container:**

```bash
getent group docker
```

The output looks similar to this, where `963` is the host's Docker group ID (GID):

```text
docker:x:963:
```

To print only the GID:

```bash
getent group docker | cut -d: -f3
```

The container mounts `/var/run/docker.sock` from the host. The socket's group ownership comes from the host, so **the `docker` group GID inside the container must match the Docker GID on the host machine**. Otherwise, the `chris` user may receive a permission-denied error when running Docker commands.

The Dockerfile defaults to `DOCKER_GID=963`, and `.devcontainer/devcontainer.json` passes the same value through `build.args`. If your host reports a different GID, change `"963"` to your host's value:

```jsonc
"build": {
    "context": "..",
    "dockerfile": "../Dockerfile",
    "args": {
        "DOCKER_GID": "963"
    }
}
```

For a quick update, run the included script from the project root:

```bash
./.devcontainer/update-docker-gid.sh
```

It checks the host's Docker GID and updates the existing `DOCKER_GID` value in `.devcontainer/devcontainer.json` while preserving the rest of the file. If the value already matches, it makes no changes.

Alternatively, when building directly from this directory, pass the host GID automatically:

```bash
docker build \
    --build-arg DOCKER_GID="$(getent group docker | cut -d: -f3)" \
    -t christopherbriddock-devcontainer .
```

If `getent group docker` returns nothing, the host's Docker group has not been created. Complete Docker's [Linux post-installation steps](https://docs.docker.com/engine/install/linux-postinstall/) for your host before configuring the container.

The group ID alone does not add your host user to the group. Follow Docker's post-installation instructions if you also want to run Docker commands without `sudo` on the host.

## Open the container

1. Open this directory in Visual Studio Code.
2. Configure `DOCKER_GID` as described above.
3. Run **Dev Containers: Reopen in Container** from the Command Palette.
4. If you change the GID later, run **Dev Containers: Rebuild Container**.

Inside the container, verify the configuration with:

```bash
id
getent group docker
stat -c '%g' /var/run/docker.sock
docker info
```

The GID reported by `getent group docker` must match the numeric GID reported by `stat`, and the `chris` user's groups must include `docker`.

> **Security note:** Access to the host Docker socket effectively grants control over the host Docker daemon. Mount it only in containers whose contents and commands you trust.

## Build timeouts

Long-running Dockerfile installation commands use GNU `timeout` with a limit of 120 seconds (two minutes) per command. This is not a two-minute limit for the entire image build.

If a command expires, the build stops with an error such as `installation failed or timed out`. The message identifies the affected installation step so you can investigate slow downloads, package repositories, or installation scripts.
