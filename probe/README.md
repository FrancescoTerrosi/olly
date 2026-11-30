# Egress probe (opt-in)

Gather evidence about what the sandbox's harness tries to reach on the
network. Deliberately separate from `olly` — the probe is never started
unless you ask for it, and it leaves no footprint on the image or launcher.

## Lifecycle

```sh
# 1. start capturing
docker compose -f probe/compose.yml up -d

# 2. run the sandbox as usual (any harness)
./olly

# 3. stop capturing
docker compose -f probe/compose.yml down

# 4. (when finished) delete the evidence
rm -rf probe/logs
```

## What to look for

The key question — "did it contact Anthropic?" — is answerable **without
decrypting anything**, because a TLS ClientHello carries the destination
hostname (SNI) in plaintext.

```sh
# every HTTPS hostname the sandbox tried to reach
docker compose -f probe/compose.yml run --rm capture \
  tshark -r /logs/egress.pcap -Y 'tls.handshake.type == 1' \
  -T fields -e tls.handshake.extensions_server_name | sort -u
```

DNS (catches non-HTTPS lookups too):

```sh
docker compose -f probe/compose.yml run --rm capture \
  tshark -r /logs/egress.pcap -Y 'dns.qry.name' \
  -T fields -e dns.qry.name | sort -u
```

Raw destination IP/port metadata:

```sh
docker compose -f probe/compose.yml run --rm capture \
  tshark -r /logs/egress.pcap -T fields -e ip.dst -e tcp.dstport | sort -u
```

## Scope / caveats

- **Host-level capture**: it sees the sandbox container's outbound traffic plus
  other host traffic. Filter by SNI/DNS/destination above.
- **Loopback is not captured** (the harness → local Ollama on 127.0.0.1 lives
  in the container's own network namespace). That's fine — we only care about
  external egress.
- This is the cheap tier: connection metadata + hostnames. For per-process
  attribution (which binary made each connection), upgrade to an eBPF sidecar
  (Tetragon / pktstat-bpf); for payload content, Qtap or mitmproxy.
- The pcap grows unbounded — keep sessions short, or add a capture filter.
