# Day 3 – Lab 3A & Lab 3B: Docker, Containers and Continuous Deployment

**Student:** Alexey
**Course:** Cloud DevOps & Platform Engineering
**Date:** December 16, 2026
**Repository:** <https://github.com/m1n1m0n0/cloud-devops-lab3a>
**Live site:** <https://m1n1m0n0.github.io/cloud-devops-lab3a/>

## Contents

1. [Summary](#summary)
2. [Environment](#environment)
3. [Lab 3A – Containerize a Website Using Docker](#lab-3a--containerize-a-website-using-docker)
4. [Lab 3A – Interview questions](#lab-3a--interview-questions)
5. [Lab 3B – Automate Docker Build and Deployment Using GitHub Actions](#lab-3b--automate-docker-build-and-deployment-using-github-actions)
6. [Lab 3B – The deploy-pages@v4 failure and how I fixed it](#lab-3b--the-deploy-pagesv4-failure-and-how-i-fixed-it)
7. [Lab 3B – Continuous deployment and negative test](#lab-3b--continuous-deployment-and-negative-test)
8. [Troubleshooting log](#troubleshooting-log)
9. [Notes on the handout](#notes-on-the-handout)
10. [What I learned](#what-i-learned)

## Summary

| Item | Result |
| --- | --- |
| Lab 3A checklist | 9/9 done, plus extra experiments (port conflict, two containers from one image, removing an image that is in use, broken `COPY`) |
| Lab 3B checklist | 11/11 done |
| Pipeline runs | 5 runs: 3 green on the first attempt, 1 intentionally red, 1 deploy failure caused by `deploy-pages@v4` that I diagnosed and fixed |
| Live site | Version 1.1, "Welcome to My Automated DevOps Pipeline!" |

The commit history follows the handout's commit messages, with one extra commit
(`Upgrade Pages actions to current major versions`) that fixes a real deployment problem described below.

```mermaid
gitGraph
    commit id: "Initial commit"
    commit id: "Create initial HTML website"
    commit id: "Add Dockerfile for website"
    commit id: "Add GitHub Actions CD pipeline" tag: "run 1"
    commit id: "Update website to version 1.1" tag: "run 2"
    commit id: "Upgrade Pages actions" tag: "run 3"
    commit id: "Introduce build error" type: REVERSE tag: "run 4"
    commit id: "Fix Docker build path" tag: "run 5"
```

## Environment

| Part | What I used |
| --- | --- |
| Lab 3A | Docker Desktop 29.10.2 on Windows 11 (WSL 2 backend, `desktop-linux` builder) instead of GitHub Codespaces. The Docker commands are identical; only the way to open port 8080 differs (a local browser instead of the Codespaces Ports tab). |
| Lab 3B | GitHub-hosted runner `ubuntu-latest`, which resolved to the `ubuntu-26.04` image |
| Base image | `nginx:alpine`: nginx 1.31.8 on Alpine Linux 3.24.4 |

## Lab 3A – Containerize a Website Using Docker

### Files

[`site/index.html`](site/index.html) is the handout's page with my name in "Created by".
[`Dockerfile`](Dockerfile) is the handout's three instructions:

```dockerfile
# Step 1: Use the official Nginx Alpine image
FROM nginx:alpine

# Step 2: Copy website files into Nginx
COPY site/ /usr/share/nginx/html/

# Step 3: Document the application port
EXPOSE 80
```

```mermaid
flowchart LR
    A[site/index.html<br/>source code] --> B[Dockerfile<br/>the recipe]
    B -- docker build --> C[my-site image<br/>packaged result]
    C -- docker run -p 8080:80 --> D[my-site-test container<br/>running instance]
    D --> E[Browser<br/>localhost:8080]
```

### Build the image

```text
$ docker build -t my-site .
#2 [internal] load metadata for docker.io/library/nginx:alpine
#5 [1/2] FROM docker.io/library/nginx:alpine@sha256:713fc2eb...
#5 CACHED
#6 [2/2] COPY site/ /usr/share/nginx/html/
#6 DONE 0.1s
#7 naming to docker.io/library/my-site:latest done

$ docker images my-site
IMAGE            ID             DISK USAGE   CONTENT SIZE
my-site:latest   1bc408a5c116       93.7MB         26.4MB
```

The build has only two steps because `FROM` and `COPY` are the only instructions that create content.
`EXPOSE` adds metadata only. `docker history my-site` shows this clearly: my `COPY` layer is 24.6 kB and
`EXPOSE 80/tcp` is 0 B, while everything else (about 52 MB of nginx and 9 MB of Alpine) comes from the base image.

```text
$ docker history my-site --format '{{.CreatedBy}} | {{.Size}}'
EXPOSE 80/tcp | 0B
COPY site/ /usr/share/nginx/html/ # buildkit | 24.6kB
RUN /bin/sh -c set -x     && apkArch="$(cat … | 52.4MB
...
ADD alpine-minirootfs-3.24.4-x86_64.tar.gz /… | 9.09MB
```

### Run and verify the container

```text
$ docker run -d -p 8080:80 --name my-site-test my-site
0733ae61384ad23be8c869518afc207da69288f367ef6a6b1520bc7aeaa303bc

$ docker ps --filter name=my-site-test
CONTAINER ID   IMAGE     COMMAND                  STATUS         PORTS                                     NAMES
0733ae61384a   my-site   "/docker-entrypoint.…"   Up 2 seconds   0.0.0.0:8080->80/tcp, [::]:8080->80/tcp   my-site-test

$ curl -s -i http://localhost:8080/
HTTP/1.1 200 OK
Server: nginx/1.31.8
Content-Type: text/html
...
    <h1>Welcome to Docker Lab 3A!</h1>
```

`docker logs my-site-test` shows the image's entrypoint scripts configuring nginx and then my own request in the access log:

```text
/docker-entrypoint.sh: Configuration complete; ready for start up
2026/12/16 17:44:01 [notice] 1#1: nginx/1.31.8
2026/12/16 17:44:01 [notice] 1#1: start worker processes
172.17.0.1 - - [16/Dec/2026:17:44:05 +0000] "GET / HTTP/1.1" 200 354 "-" "curl/8.21.0" "-"
```

`docker inspect` (the fields that matter for this lab):

```text
State=running StartedAt=2026-12-16T17:44:01.247984128Z RestartCount=0
Image=sha256:1bc408a5c11639f2393b6151240e4c32327700f440ff719921db3076fcd5ed16
IP=172.17.0.2
Ports={"80/tcp":[{"HostIp":"0.0.0.0","HostPort":"8080"},{"HostIp":"::","HostPort":"8080"}]}
Entrypoint=["/docker-entrypoint.sh"] Cmd=["nginx","-g","daemon off;"]
ExposedPorts={"80/tcp":{}} StopSignal=SIGQUIT
```

What this shows:

- The container has its own IP (`172.17.0.2`) on Docker's bridge network. The request in the log came from `172.17.0.1`, the bridge gateway, because Docker forwards host port 8080 into the container.
- `ExposedPorts` comes from my `EXPOSE 80`, but the actual mapping in `Ports` comes from `-p 8080:80` on `docker run`.
- I never wrote a `CMD`, yet the container runs `nginx -g "daemon off;"`. That command is inherited from the base image. `daemon off` keeps nginx in the foreground, which is what keeps the container alive.

Inside the container, my file sits next to nginx's default error page:

```text
$ docker exec my-site-test ls -la /usr/share/nginx/html/
-rw-r--r--    1 root     root           497 Oct 21 17:54 50x.html
-rwxr-xr-x    1 root     root           354 Dec 16 17:43 index.html
```

The website in the browser (version 1.0):

![Lab 3A website version 1.0 running in a container on localhost:8080](docs/images/lab3a-site-v1.png)

### Container lifecycle

| Step | Command | What I observed |
| --- | --- | --- |
| Stop | `docker stop my-site-test` | Gone from `docker ps`; `docker ps -a` shows `Exited`. `curl localhost:8080` then fails (HTTP 000, curl exit 7: cannot connect). |
| Start | `docker start my-site-test` | `Up Less than a second`: the same container, with the same ID and name, runs again |
| Restart | `docker restart my-site-test` | New `StartedAt` time; `RestartCount` stays 0 because that counter is only for restarts done by a restart policy |
| Remove image while in use | `docker rmi my-site` | Refused: `conflict: unable to delete my-site:latest (must be forced) - container 0733ae61384a is using its referenced image` |
| Remove container | `docker stop` then `docker rm my-site-test` | Container deleted |
| Remove image | `docker rmi my-site` | `Untagged: my-site:latest`, `Deleted: sha256:1bc408a5...` |

### Version 2.0

I changed `<p>Version: 1.0</p>` to `<p>Version: 2.0</p>`, rebuilt the image as `my-site:v2` and ran it as `my-site-v2`:

```text
$ docker build -q -t my-site:v2 .
sha256:4e4d1b7538bdf2a7f49cceb2cd8ebe366f1e6f2e0c672d0ee308b3b62779e569

$ docker run -d -p 8080:80 --name my-site-v2 my-site:v2
$ curl -s http://localhost:8080/ | grep Version
    <p>Version: 2.0</p>
```

![Lab 3A website version 2.0 after rebuilding the image](docs/images/lab3a-site-v2.png)

The new image has a different ID (`4e4d1b7538bd`) from version 1.0 (`1bc408a5c116`), even though only one line changed.
The image is an immutable snapshot of the files at build time, so the change only reaches a container through a rebuild.

I made this change locally only and did not commit it. Lab 3B continues from version 1.0 in GitHub and changes it to 1.1,
so committing 2.0 here would have made the Lab 3B step from 1.0 to 1.1 impossible.

### Extra experiments

| Experiment | Command | Result and what it teaches |
| --- | --- | --- |
| Same host port twice | `docker run -d -p 8080:80 --name my-site-dup my-site` while `my-site-test` was running | `Bind for 0.0.0.0:8080 failed: port is already allocated`. Docker still created the container, in the `Created` state, so I had to `docker rm my-site-dup` afterwards. A failed `docker run` can leave a container behind. |
| Two containers from one image | `docker run -d -p 8081:80 --name my-site-second my-site` | `8081 -> HTTP 200`. Both containers ran from the same image on different host ports. |
| Broken `COPY` path | Built a copy of the project with `COPY invalid-folder/ ...` | `ERROR: failed to calculate checksum of ref ...: "/invalid-folder": not found`. The build fails before an image exists. This is the same error that Lab 3B's negative test later produced on GitHub. |

### Lab 3A checklist

| Task | Done | Evidence |
| --- | --- | --- |
| Create a GitHub repository named `cloud-devops-lab3a` | Yes | This repository |
| Create `site/index.html` with customized content | Yes | Commit `e944ffc` "Create initial HTML website" |
| Write a Dockerfile using `nginx:alpine` | Yes | Commit `854a6a5` "Add Dockerfile for website" |
| Build an image named `my-site` | Yes | [Build the image](#build-the-image) |
| Run the container on port 8080 | Yes | [Run and verify the container](#run-and-verify-the-container) |
| Verify the website in a browser | Yes | Version 1.0 screenshot |
| Execute `docker ps`, `docker logs` and `docker inspect` | Yes | Outputs above |
| Stop, restart and remove the container | Yes | [Container lifecycle](#container-lifecycle) |
| Build a second image with website Version 2.0 | Yes | [Version 2.0](#version-20) |

## Lab 3A – Interview questions

1. **What is the difference between a Docker image and a Docker container?**
   An image is a read-only, layered package of a filesystem plus metadata such as the default command and exposed ports.
   A container is a running (or stopped) instance of an image, with its own writable layer, process, network address and name.
   In my lab, `my-site` (image `1bc408a5c116`) was the image, and `my-site-test` and `my-site-second` were two containers made from it.

2. **Why do we need a Dockerfile?**
   It records how to build the image as code: the base, the files and the settings. The build can then be repeated on any machine,
   reviewed in Git and run automatically by CI. The same three lines built my image on Windows and on GitHub's Ubuntu runner.

3. **What is the purpose of `FROM`?**
   It picks the base image that every later instruction builds on. `FROM nginx:alpine` gave me a working web server on
   Alpine Linux, including its entrypoint and its `CMD ["nginx", "-g", "daemon off;"]`, so I did not have to install or configure nginx myself.

4. **What is the difference between `COPY` and `RUN`?**
   `COPY` takes files from the build context on the host and puts them into the image. `RUN` executes a command inside the image
   during the build, for example `apk add curl`, and saves the result as a new layer. My Dockerfile needed only `COPY`, because nothing had to be installed or compiled.

5. **What is the difference between `EXPOSE` and `-p`?**
   `EXPOSE 80` only documents which port the application listens on. It appears as `ExposedPorts` in `docker inspect` and opens nothing.
   `-p 8080:80` on `docker run` actually publishes the port: Docker forwards traffic from host port 8080 to container port 80.
   Without `-p`, the site would not have been reachable from the browser, even with `EXPOSE`.

6. **Can multiple containers run from the same image?**
   Yes. I ran `my-site-test` on 8080 and `my-site-second` on 8081 from the same image at the same time, and both answered with HTTP 200.
   Each container gets its own writable layer, so they do not affect each other. They do need different host ports.

7. **What happens when we stop a container?**
   Docker sends the image's stop signal (`SIGQUIT` for nginx, shown as `StopSignal` in `docker inspect`) so the process can shut down cleanly.
   If the process has not exited after the timeout (10 seconds by default), Docker sends `SIGKILL`. The container then shows as `Exited`
   in `docker ps -a`, but it still exists with its configuration and writable layer, which is why `docker start` brought the same container back.

8. **Does deleting a container delete its image?**
   No. `docker rm` deletes only the container. The image stays until `docker rmi`. The reverse is blocked: `docker rmi my-site` was refused
   while a container still referenced the image.

9. **Why do we rebuild an image after changing application code?**
   An image is a snapshot taken at build time. `COPY` copied `index.html` into the image when it was built, so editing the file on the host
   changes nothing inside existing images or containers. Changing Version to 2.0 needed `docker build -t my-site:v2 .`, which produced a new image ID.

10. **Why is Nginx used in this lab?**
    The site is static HTML, so it needs a web server, not an application runtime. Nginx is fast and widely used, and the official
    `nginx:alpine` image already serves `/usr/share/nginx/html/` on port 80. One `COPY` line therefore gives a working site in a small image
    (26.4 MB of content).

## Lab 3B – Automate Docker Build and Deployment Using GitHub Actions

### GitHub Pages setup

Settings → Pages → Build and deployment → Source: **GitHub Actions**. The repository is public.
After the first deployment, the Pages API reports `build_type: workflow` and the URL <https://m1n1m0n0.github.io/cloud-devops-lab3a/>.

### The workflow

[`.github/workflows/deploy.yml`](.github/workflows/deploy.yml) is the handout's workflow, with one change:
the three Pages actions use their current major versions. The reason is in the next section.

| Section | Setting | Why |
| --- | --- | --- |
| Triggers | `push` to `main`, `workflow_dispatch` | Deploy on every push to `main`; allow manual runs from the Actions tab |
| Permissions | `contents: read`, `pages: write`, `id-token: write` | Read the code, publish to Pages, and request the OIDC token that `deploy-pages` uses to prove which workflow is deploying |
| Job 1 `build-image` | `checkout@v5`, `docker build -t my-site:${{ github.sha }} .`, then run the container and `curl --fail` it | Every build is tagged with the full commit SHA, for example `my-site:3730a3b64a019498ee20db1b8c9078711b0e61a4`, so each image can be traced to the commit it came from |
| Job 2 `deploy` | `needs: build-image`, environment `github-pages`, then `configure-pages@v6`, `upload-pages-artifact@v5` with `path: ./site`, `deploy-pages@v5` | Runs only if job 1 succeeded, uploads only `site/` (not the Dockerfile or workflow), and publishes it |

```mermaid
flowchart TB
    subgraph J1[Job 1: build-image]
        A1[Checkout] --> A2[docker build<br/>my-site:github.sha] --> A3[docker run -p 8080:80<br/>sleep 3, curl --fail<br/>docker rm -f]
    end
    subgraph J2[Job 2: deploy - needs build-image]
        B1[Checkout] --> B2[configure-pages] --> B3[upload-pages-artifact<br/>path ./site] --> B4[deploy-pages]
    end
    J1 -- success --> J2
    B4 --> P[GitHub Pages]
```

An important point about this design: GitHub Pages does not run my Docker container. It serves the static files from `site/`.
The Docker image is built and tested only as a quality gate. If the files cannot be packaged and served by nginx, nothing is deployed.
In production, the same image would be pushed to a registry and run on a container platform such as ECS, AKS or Cloud Run.

### Run history

| Run | Commit | Result | Jobs | What it shows |
| --- | --- | --- | --- | --- |
| [#1](https://github.com/m1n1m0n0/cloud-devops-lab3a/actions/runs/49866146140) | `e82ebe5` Add GitHub Actions CD pipeline | Attempt 1 failed in `deploy`; the re-run was green | build-image 22s, deploy 20s | Version 1.0 went live after the re-run |
| [#2](https://github.com/m1n1m0n0/cloud-devops-lab3a/actions/runs/49867449025) | `003b78a` Update website to version 1.1 | Failed in `deploy` on both attempts | build-image 18s, deploy 8s | The handout's `deploy-pages@v4` fails consistently, not by chance |
| [#3](https://github.com/m1n1m0n0/cloud-devops-lab3a/actions/runs/49873444249) | `2b41adc` Upgrade Pages actions | Green on the first attempt | build-image 10s, deploy 12s | The fix works; version 1.1 went live |
| [#4](https://github.com/m1n1m0n0/cloud-devops-lab3a/actions/runs/49873851670) | `6e5a512` Introduce intentional Docker build error | Red (intended) | build-image failed after 5s, deploy skipped | A failed build blocks the deploy |
| [#5](https://github.com/m1n1m0n0/cloud-devops-lab3a/actions/runs/49874024529) | `3730a3b` Fix Docker build path | Green on the first attempt | build-image 17s, deploy 11s | Recovery; version 1.1 deployed again |

## Lab 3B – The deploy-pages@v4 failure and how I fixed it

The first run failed in the `deploy` job, although `build-image` was green and the upload step had just succeeded:

![Run 1: build-image passed, deploy failed with No artifacts named github-pages were found](docs/images/lab3b-run1-deploy-failure.webp)

The deploy log shows the timing:

```text
Upload Pages artifact   18:00:39.4876  Artifact github-pages has been successfully uploaded! Final size is 494 bytes. Artifact ID is 17030902298
Deploy to GitHub Pages  18:00:40.2314  Found 0 artifact(s)
Deploy to GitHub Pages  18:00:40.3710  ##[error]Error: No artifacts named "github-pages" were found for this workflow run.
```

The artifact existed: the run page listed it, and the GitHub API returned it with a size of 494 bytes. Yet `deploy-pages@v4` found 0 artifacts less than a second later.

How I narrowed it down:

1. **Re-ran only the failed job of run 1.** It passed with `Found 1 artifact(s)`, and version 1.0 went live. On its own, this looked like a one-off timing problem.
2. **Pushed version 1.1 (run 2).** It failed in exactly the same way on the first attempt: `Found 0 artifact(s)`. So the problem is repeatable, not a one-off.
3. **Re-ran run 2's failed job.** This time the result was `Found 2 artifact(s)` and `Multiple artifacts named "github-pages" were unexpectedly found for this workflow run. Artifact count is 2.` The re-run had uploaded a second copy, and the action refused to choose between them.

My reading: the action version the handout uses (`deploy-pages@v4`, a 2024 release that also printed a "Node.js 20 is deprecated" warning)
looks up the artifact once, immediately, and does not cope with the artifact list it gets back today. It sees either none or too many.
Run 1's re-run only worked because it happened to find exactly one.

**The fix:** I upgraded to the current releases of all three Pages actions in commit `2b41adc`:

| Action | Handout | Now | Release |
| --- | --- | --- | --- |
| `actions/configure-pages` | v5 (Node 20) | v6 | v6.0.0, 2026-03-25: Node 24 |
| `actions/upload-pages-artifact` | v4 | v5 | v5.0.0, 2026-04-10: uses `upload-artifact` v7 |
| `actions/deploy-pages` | v4 (Node 20) | v5 | v5.0.1, 2026-09-01: Node 24, backoff and jitter in deployment polling |

**Verification:** runs #3 and #5 both deployed on the first attempt, with `Found 1 artifact(s)` and `Reported success!`, and without the Node 20 deprecation warning.
I upgraded all three actions in one commit so that the upload and deploy steps come from matching current releases.

## Lab 3B – Continuous deployment and negative test

### Version 1.1 deployed automatically

Commit `003b78a` changed the heading to "Welcome to My Automated DevOps Pipeline!" and the version to 1.1. The smoke test on the runner served the new page:

```text
$ docker run -d -p 8080:80 --name test-site my-site:3730a3b64a019498ee20db1b8c9078711b0e61a4
$ sleep 3
$ curl --fail http://localhost:8080
    <h1>Welcome to My Automated DevOps Pipeline!</h1>
    <p>Version: 1.1</p>
    <p>Created by: Alexey</p>
$ docker rm -f test-site
```

GitHub Pages after the deploy:

![GitHub Pages serving version 1.1 after the automated deployment](docs/images/lab3b-pages-v1-1.png)

### Negative test: break the build

Commit `6e5a512` changed `COPY site/` to `COPY invalid-folder/`. Run #4:

```text
build-image  Build Docker image  #6 ERROR: failed to calculate checksum of ref ...: "/invalid-folder": not found
build-image  Build Docker image  ##[error]Process completed with exit code 1.
```

| Job or step | Result |
| --- | --- |
| build-image → Build Docker image | failure |
| build-image → Smoke test container | skipped (a failed step stops the rest of the job) |
| deploy | skipped, because of `needs: build-image` |
| Live site during the red run | Still "Welcome to My Automated DevOps Pipeline!", Version 1.1 (checked with `curl` while run #4 was red) |

This is the most important result of Lab 3B. A broken commit reached `main`, but users never saw it. The last good version stayed live.

Commit `3730a3b` restored `COPY site/`, and run #5 was green on the first attempt.

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant GH as GitHub (main)
    participant B as build-image
    participant D as deploy
    participant P as GitHub Pages
    Dev->>GH: push 6e5a512 (COPY invalid-folder/)
    GH->>B: start run #4
    B-->>GH: docker build fails, exit 1
    GH--xD: skipped (needs: build-image)
    Note over P: still serves version 1.1
    Dev->>GH: push 3730a3b (COPY site/)
    GH->>B: start run #5
    B->>D: build + smoke test pass
    D->>P: deploy version 1.1
```

### Lab 3B checklist

| Task | Done | Evidence |
| --- | --- | --- |
| Configure GitHub Pages using GitHub Actions as the source | Yes | Pages `build_type: workflow` |
| Create `.github/workflows/deploy.yml` | Yes | Commit `e82ebe5` |
| Configure push and manual workflow triggers | Yes | `push: branches: [ main ]` and `workflow_dispatch:` |
| Create the build-image job | Yes | Runs #1 to #5 |
| Build a Docker image using the commit SHA as its tag | Yes | `my-site:3730a3b64a019498ee20db1b8c9078711b0e61a4` in run #5 |
| Run a container smoke test using curl | Yes | `curl --fail http://localhost:8080` output above |
| Configure the deploy job using `needs: build-image` | Yes | Deploy skipped in run #4 |
| Upload the site directory as a Pages artifact | Yes | `path: ./site`, 494-byte artifact |
| Deploy the website successfully | Yes | Runs #3 and #5 green on the first attempt |
| Update the website and verify automatic redeployment | Yes | Version 1.1 screenshot |
| Introduce an intentional build failure and demonstrate recovery | Yes | Runs #4 (red) and #5 (green) |

## Troubleshooting log

These are the problems I actually ran into, not the handout's list.

| Problem | Cause | Fix |
| --- | --- | --- |
| `deploy-pages@v4`: "No artifacts named github-pages were found", and on a re-run "Multiple artifacts ... Artifact count is 2" | The 2024 action version does not reliably find the artifact uploaded in the same run | Upgraded the three Pages actions (commit `2b41adc`); every later run was green on the first attempt |
| Local history and GitHub had different first commits | I prepared the commits locally, and the GitHub repository was created with "Add a README file", which makes its own first commit | Rebased my lab commits onto GitHub's `Initial commit` before the first push, so the history is one straight line without a force-push |
| `port is already allocated` left a container behind | `docker run` creates the container before it binds the port | `docker rm my-site-dup`; check `docker ps -a` after a failed `run` |
| `docker rmi my-site`: conflict, image in use | A container, even a stopped one, still references the image | `docker stop` and `docker rm` the container first |
| `docker exec my-site-test ls /usr/share/nginx/html/` failed with a `C:/Program Files/Git/usr/share/...` path | Git Bash on Windows rewrites arguments that look like Unix paths before Docker receives them | Set `MSYS_NO_PATHCONV=1` (or run the command from PowerShell) |
| `docker inspect --format '{{.NetworkSettings.IPAddress}}'`: map has no entry for key "IPAddress" | Docker 29 no longer has that top-level field | `{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}` |

## Notes on the handout

- **Pages action versions:** `configure-pages@v5`, `upload-pages-artifact@v4` and `deploy-pages@v4` failed for me on two runs in a row (details above). The current versions (v6, v5, v5) worked on every run.
- **Version 2.0 versus 1.1:** Lab 3A changes the site to version 2.0, and Lab 3B then expects version 1.0 in GitHub and changes it to 1.1. This only works if the Lab 3A change is not committed, which the handout does not say. I kept 2.0 local.
- **README:** Lab 3B's expected structure leaves out `README.md`, although Lab 3A creates one. It is still in the repository.
- **`sleep 3` in the smoke test:** this worked on every run, because nginx starts in about a second. A retry loop such as `curl --retry 5 --retry-connrefused` would be more robust than a fixed wait, but I kept the handout's version.

## What I learned

1. **Dockerfile, image and container are three separate things.** The Dockerfile is code, the image is an immutable artifact with an ID, and a container is a process made from it. Changing code means a new image (`1bc408a5c116` became `4e4d1b7538bd` for a one-line change).
2. **`EXPOSE` documents and `-p` publishes.** `docker inspect` shows them in two separate places: `ExposedPorts` and `Ports`.
3. **A pipeline is a chain of gates.** `needs: build-image` meant a broken `COPY` on `main` was never deployed. The live site stayed on the last good version during the red run.
4. **Tagging images with the commit SHA makes every build traceable** to the exact code it came from.
5. **"It worked after a re-run" is not a fix.** The first deploy failure looked random. Pushing again showed it was repeatable, and the re-run's "2 artifacts" error pointed to the action version. Upgrading fixed it, and two first-attempt green runs confirmed the fix.
6. **Pages hosts files, not containers.** Docker here is a build-and-test gate. Running the container in production would need a registry and a container platform.
