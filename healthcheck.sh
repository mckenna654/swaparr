#!/bin/sh
# Container health: Swaparr serves its page, reaches Dispatcharr through its own
# proxy, and Dispatcharr accepts the API key. Docker and Unraid show "unhealthy"
# otherwise, and the reason is in the health log (docker inspect swaparr).
PORT="${NGINX_PORT:-8080}"
BASE="http://127.0.0.1:${PORT}"

if ! wget -q -T 5 -O /dev/null "${BASE}/" 2>/dev/null; then
  echo "Swaparr is not serving its page on port ${PORT}."
  exit 1
fi

# busybox wget exits non-zero on any HTTP error and names the status on stderr.
if reply=$(wget -q -T 8 -O /dev/null "${BASE}/dispatcharr-api/proxy/ts/status" 2>&1); then
  echo "Swaparr is serving and Dispatcharr is answering."
  exit 0
fi
code=$(printf '%s\n' "$reply" | sed -n 's/.*HTTP\/[0-9.]* \([0-9][0-9][0-9]\).*/\1/p' | head -n 1)

case "$code" in
  403)
    # Dispatcharr only answers 403 after it has accepted the key (a wrong key is
    # 401), so the URL and key are right. This check comes from inside the
    # container, so Dispatcharr sees it as 127.0.0.1; a Network Access list that
    # only allows the home network refuses it while phones still work.
    echo "Healthy: Dispatcharr accepted the API key but refused this check (HTTP 403)."
    echo "That is expected when Dispatcharr's Settings > Network Access does not include 127.0.0.1."
    echo "If Swaparr itself also shows HTTP 403, the key belongs to a user who is not an admin."
    exit 0
    ;;
  401)
    echo "Dispatcharr rejected the API key (HTTP 401). Check DISPATCHARR_API_KEY."
    ;;
  429)
    echo "Dispatcharr is refusing API keys from Swaparr after too many wrong attempts (HTTP 429). Check DISPATCHARR_API_KEY, then wait a few minutes."
    ;;
  502|503|504)
    echo "Swaparr could not reach Dispatcharr (HTTP ${code}). Check DISPATCHARR_URL and that Dispatcharr is running."
    ;;
  "")
    echo "Dispatcharr did not answer through Swaparr's proxy (${reply:-no reply}). Check DISPATCHARR_URL and that Dispatcharr is running."
    ;;
  *)
    echo "Dispatcharr answered HTTP ${code} through Swaparr's proxy. Check DISPATCHARR_URL and DISPATCHARR_API_KEY."
    ;;
esac
exit 1
