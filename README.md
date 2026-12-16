# cloud-devops-lab3a

[![Build and Deploy](https://github.com/m1n1m0n0/cloud-devops-lab3a/actions/workflows/deploy.yml/badge.svg)](https://github.com/m1n1m0n0/cloud-devops-lab3a/actions/workflows/deploy.yml)

Hands-on Docker Containerization Lab for Day 3 of the Cloud DevOps & Platform Engineering course.

**Student:** Alexey
**Live site:** <https://m1n1m0n0.github.io/cloud-devops-lab3a/>
**Full write-up:** [lab3-assignment.md](lab3-assignment.md)

## What this repository shows

| Lab | What it does | Where to look |
| --- | --- | --- |
| Lab 3A | Packages a static website into an `nginx:alpine` Docker image, runs it as a container and goes through the container lifecycle | [Dockerfile](Dockerfile), [site/index.html](site/index.html), [Lab 3A evidence](lab3-assignment.md#lab-3a--containerize-a-website-using-docker) |
| Lab 3B | A GitHub Actions pipeline that builds the image, smoke-tests the container and deploys the site to GitHub Pages on every push to `main` | [.github/workflows/deploy.yml](.github/workflows/deploy.yml), [Lab 3B evidence](lab3-assignment.md#lab-3b--automate-docker-build-and-deployment-using-github-actions) |

## Repository structure

```text
cloud-devops-lab3a/
├── .github/workflows/deploy.yml   # Lab 3B: build-image -> deploy pipeline
├── Dockerfile                     # Lab 3A: nginx:alpine + site/
├── site/index.html                # the website
├── docs/images/                   # screenshots used in the write-up
├── lab3-assignment.md             # the full lab report
└── README.md
```

## Run it locally

```bash
docker build -t my-site .
docker run -d -p 8080:80 --name my-site-test my-site
curl http://localhost:8080
docker rm -f my-site-test
```

## Pipeline

```mermaid
flowchart LR
    A[Push to main] --> B[build-image<br/>docker build + curl smoke test<br/>upload site/ as Pages artifact]
    B -- success --> C[deploy<br/>deploy-pages]
    B -- failure --> D[deploy skipped<br/>live site unchanged]
    C --> E[m1n1m0n0.github.io/cloud-devops-lab3a]
```
