#!/bin/sh
# Builds the add-on and checks that it starts and answers on both front doors.
set -eu
docker build -t opengym-addon opengym
rm -rf data && mkdir data
yq -o=json '.options' opengym/config.yaml > data/options.json
docker run -d --name app -v "$PWD/data:/data" opengym-addon
# Without a Tailscale login the add-on waits up to a minute, then starts on its fallback origin.
for i in $(seq 120); do
  if docker exec app wget -qO- http://127.0.0.1:8088/api/health 2>/dev/null; then
    echo
    # Profiles cannot be created through the public (Funnel) door by default.
    docker exec app node -e "fetch('http://127.0.0.1:8088/api/register/password',{method:'POST',headers:{'content-type':'application/json'},body:'{}'}).then(r=>{console.log('signup via funnel:',r.status);process.exit(r.status===403?0:1)})"
    # MCP answers (401 without a token is the expected answer).
    for j in $(seq 20); do
      docker exec app node -e "fetch('http://127.0.0.1:8088/mcp',{method:'POST'}).then(r=>{console.log('mcp:',r.status);process.exit(r.status===401?0:1)})" && break
      [ "$j" -lt 20 ] || { docker logs app; exit 1; }
      sleep 1
    done
    echo; docker logs app 2>&1 | tail -20; docker rm -f app; exit 0
  fi
  sleep 1
done
docker logs app; docker rm -f app; exit 1
