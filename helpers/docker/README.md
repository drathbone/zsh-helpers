# docker: short Docker and Compose commands

Short, memorable commands for everyday Docker and Docker Compose work, with
safety checks on the ones that can take everything down.

## Setup

1. Have Docker running: on a Mac, **Docker Desktop**, **OrbStack** or
   **Colima** all provide the `docker` command.
2. Add `docker` to `ZSH_HELPERS` in `~/.zshrc` (see the main
   [README](../../README.md)) and open a new terminal.

That's all for the usual setup, where each project folder has its own
`compose.yaml` (or `docker-compose.yml`) and you run commands from inside
that folder.

### Optional: one big compose file, sudo, or a remote Docker

Set these in `~/.zshrc` (before or after loading the helpers):

```bash
# All dc* commands use one master compose file, wherever you are:
ZH_DOCKER_COMPOSE=(docker compose -f ~/stack/docker-compose.yml)

# ...with Compose profiles too:
ZH_DOCKER_COMPOSE=(docker compose --profile all -f ~/stack/docker-compose.yml)

# The docker command itself, e.g. needing sudo (Linux) or a remote context:
ZH_DOCKER=(sudo docker)
ZH_DOCKER=(docker --context my-server)
```

`ZH_DOCKER_COMPOSE` wins for the `dc*` commands; otherwise they use
`ZH_DOCKER` + `compose`. Leave both unset for normal use.

## Everyday use

```bash
cd ~/projects/my-app
dcup                 # start (or update) everything in this folder's compose file
dpss                 # what's running?
dclogs web           # follow the web service's logs (Ctrl-C to stop)
dcpull && dcup       # update images, then recreate what changed
dcdown               # stop it all (asks first)
```

## Commands

**Compose** (the compose file in the current folder, or `ZH_DOCKER_COMPOSE`).
Name services to act on just those; name none to act on all.

| Command | Does |
|---|---|
| `dcrun <args>` | `docker compose <args>`: anything the short commands don't cover |
| `dcup [svc…]` | Start or update: `up -d --build --remove-orphans` |
| `dcrec [svc…]` | Force-recreate containers, even if nothing changed |
| `dcdown [svc…]` | Stop and remove containers. **Asks first if no service is named** |
| `dcstop [svc…]` | Stop (containers kept) |
| `dcstart [svc…]` | Start stopped containers |
| `dcrestart [svc…]` | Restart |
| `dcpull [svc…]` | Pull newer images (run `dcup` afterwards to use them) |
| `dclogs [svc…]` | Follow logs, starting from the last 50 lines |

**Containers** (any container, compose or not):

| Command | Does |
|---|---|
| `dps` | All containers, running and stopped |
| `dpss` | Tidy table: name, state, status, image, sorted by name |
| `dlogs <name>` | Follow one container's logs (last 50 lines) |
| `dexec <name> [cmd…]` | Run a command in a container; with no command, opens a shell (bash if it has one, else sh) |
| `dips` | IP address(es) of each running container |
| `ddf` | Docker's disk usage: images, containers, volumes, build cache |
| `dprune [--all]` | Clean up: shows disk usage, then Docker lists what it will remove and asks. `--all` also removes images no container uses |

Run `zh docker` for a reminder at any time. Extra options pass straight
through, e.g. `dclogs --since 10m web`, `dps --filter status=exited`.

## Safety

- **`dcdown` with no service named** stops and removes *every* container in
  the project, so it asks `[y/N]` first. Naming services skips the question.
- **`dprune` never removes volumes**, which is where containers keep
  their data. To remove unused volumes, do it deliberately:
  `docker volume ls`, then `docker volume rm <name>`.
- There's deliberately no "delete everything" command. If you need one,
  type the real Docker commands so you see what you're doing.

## Troubleshooting

| Problem | Fix |
|---|---|
| `Cannot connect to the Docker daemon` | Start Docker Desktop / OrbStack / Colima. |
| `no configuration file provided: not found` | You're not in a folder with a compose file, and `ZH_DOCKER_COMPOSE` isn't set. `cd` to the project first. |
| `permission denied ... docker.sock` (Linux) | Add yourself to the `docker` group, or set `ZH_DOCKER=(sudo docker)`. |
| `dcdown` says `Cancelled` straight away | It needs a real keyboard answer; it won't take one from a pipe or script. Name the services, or run `dcrun down` directly in scripts. |
