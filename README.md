# Tiny HTTP service

[Open the GitHub Pages demo](https://pandey-raghvendra.github.io/tiny-http-rollout/) for sample responses, the Minikube rollout result, and the local start command.

Requires a running local Docker Engine with Docker Compose. The first build may download the public Python base image. The service runs locally and needs no cloud account, payment card, or credentials.

## Start and check health

```sh
docker compose up --build --wait
docker compose ps
curl -fsS http://127.0.0.1:8000/health
curl -fsS http://127.0.0.1:8000/hello
```

Compose should show `web` as healthy. Both endpoints return HTTP 200. The health response is `{"status": "ok"}` and the greeting is `{"message": "Hello, world!"}`. Use `docker compose down` to stop the service.

Docker restarts the container if the service process exits unexpectedly. The health check reports whether the HTTP endpoint responds. A failing check alone marks the container unhealthy and leaves it running. [Docker restart policies](https://docs.docker.com/engine/containers/start-containers-automatically/)

## Tests

With Python 3.10 or newer, run `python3 -m unittest discover -s tests -v`. The two tests make real HTTP requests to a temporary local port and check the response status, content type, and body.

## Minikube and a rolling update

From the project root, with Docker, Minikube, and kubectl installed:

```sh
minikube start -p tiny-http --driver=docker --keep-context
docker build -t tiny-http-service:1.0 .
docker build --build-arg SERVICE_VERSION=2.0 -t tiny-http-service:2.0 .
minikube -p tiny-http image load --daemon tiny-http-service:1.0
minikube -p tiny-http image load --daemon tiny-http-service:2.0
kubectl --context tiny-http apply -f k8s/service.yaml
bash scripts/check-rollout.sh
```

The Deployment keeps two ready replicas during the update and starts one extra Pod at a time. Readiness gates traffic, and terminating Pods keep serving briefly while endpoint changes propagate. [Kubernetes rolling updates](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/#rolling-update-deployment), [Pod termination](https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/#pod-termination)

The check sends a fresh request to the Kubernetes Service about every 50 ms before, during, and after the image update. It fails on a dropped or incorrect response and requires successful responses from both versions. To repeat it, apply the manifest again to restore version 1.0. Use `minikube stop -p tiny-http` when finished.

The verified run on Minikube v1.36.0 with Kubernetes v1.33.1 returned 82 successful responses from version 1.0 and 178 from version 2.0, with zero failures. The Service had two ready endpoints after the update.

## Alert and first response

Alert when the Kubernetes Service has zero ready endpoints for 30 seconds. With no ready backend, it cannot serve new requests, and the 30-second window filters brief transitions.

```sh
kubectl --context tiny-http -n tiny-http get pods
kubectl --context tiny-http -n tiny-http get endpointslices -l kubernetes.io/service-name=tiny-http
kubectl --context tiny-http -n tiny-http logs -l app=tiny-http --tail=30
kubectl --context tiny-http -n tiny-http get events --sort-by=.lastTimestamp
```

Check for failing readiness probes, missing local images, or scheduling problems. If a rollout caused the outage, run `kubectl --context tiny-http -n tiny-http rollout undo deployment/tiny-http`, then watch rollout status and confirm ready endpoints return.

## One thing I'd change

I'd extend the rollout test with concurrent slow requests and check that in-flight responses finish during shutdown.
