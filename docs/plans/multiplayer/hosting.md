# Multiplayer hosting and traffic budget

[Beta plan](README.md) · [Operator checklist](qualification.md#public-service-checklist)

Provider terms checked 12 December 2026. Estimates assume one occupied room, one pilot per aircraft and prices in USD before tax. Capacity and latency still need measurement.

**Start with scheduled sessions on a free VM if available.** For continuous access, evaluate a paid VPS only after approval. Choose the region by measuring round-trip time, jitter and loss from pilot networks. Make the endpoint configurable so changing hosts needs no client rebuild.

## Hosts for native QUIC over UDP

| Candidate | Cost and limits | Decision |
| --- | --- | --- |
| [Oracle Cloud Always Free · Ampere A1](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm) | Published allowance of 1,500 OCPU-hours and 9,000 GB-hours per month across eligible A1 instances. Oracle describes this as 2 OCPUs and 12 GB for an Always Free tenancy. | First candidate if available. Try one Linux Arm64 relay at 1 OCPU and 4 GB. Require a reproducible Arm build, identical codec fixtures, a valid public route and a new load test. Check all shared allowances before increasing size. |
| [Oracle Cloud Always Free · x86](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm) | Eligible AMD E2.1.Micro with 1/8 OCPU, 1 GB RAM, one public IP and up to 50 Mbps internet bandwidth. Account allowance of 10 TB outbound per month. | Verify capacity in the home region and the Always Free label on compute and disk. Oracle may reclaim idle instances and offers [no free-tier SLA](https://www.oracle.com/cloud/free/faq/). |
| Existing self-hosted machine | No VM rent. Check electricity costs, ISP terms and address fees. | Use for invited tests only if the host is isolated, public address exposure is acceptable and a client on another network can join. Local forwarding alone cannot resolve [carrier-grade NAT](https://www.tp-link.com/ca/support/faq/785/). |
| [DigitalOcean Basic, bundled](https://www.digitalocean.com/pricing/droplets) | USD 6/month for 1 shared vCPU, 1 GiB RAM, [public IPv4](https://www.digitalocean.com/products/droplets) and 1,000 GiB outbound at full allowance. | Metered reference for a small public room. Watch transfer as occupancy grows. |
| [OVHcloud VPS-1, US listing](https://us.ovhcloud.com/vps/) | From USD 4.54/month with 2 vCores, 4 GB RAM, IPv4, 500 Mbps and unmetered traffic in US regions. | First choice for sustained use if routes test well. Verify local pricing and term. Some Asia-Pacific locations have quotas. |

### Choosing the first site

For a Colombia-centered rehearsal, check [Bogotá, sa-bogota-1](https://docs.oracle.com/en-us/iaas/releasenotes/changes/d332ad8f-ad0b-48f8-8577-33da7766ee36/) first. A listed region does not establish free signup, stock or fast routing from a particular ISP. Always Free compute depends on the tenancy's home region. Confirm eligibility and available shapes before relying on it. Check public addressing, storage, snapshots, network and logging costs independently. Keep the deployment reproducible because idle instances can be reclaimed. Never depend on trial credits.

Measure a direct game handshake and ten minutes of real pilot-to-relay samples from each available network during the planned event hour. Compare the accessible free site against an alternative reachable test host, ideally also from a second country. Prefer the site with the most pilots meeting the [motion and admission targets](qualification.md#qualification-cards). Use p95 delay, loss and route stability to break ties. A domestic server can still have a poor route.

For the invited self-hosted test, put the relay in a small isolated Linux VM with no access to personal files or the host control network. Only the game endpoint should face players. Check external UDP reachability before promising a session and measure available upload under normal household traffic. If unavailable or operator exposure is unacceptable, move the same build to a verified free cloud host. Keep administrative access private and logging bounded. No player needs a VPN.

## Server egress for flight updates

Each 50 ms tick packs the records due for each recipient into groups of up to 20. A group carries a 16-byte header and 48 bytes per aircraft, plus an assumed 80 bytes of IP, UDP and QUIC overhead. For `k` records, count `48k + 96 × ceil(k / 20)` bytes. Sum across recipients and ticks. Validate packet sizes and byte counts at the IP layer with [QUIC DATAGRAM](https://www.rfc-editor.org/rfc/rfc9221.html) enabled.

**Full** sends all other aircraft at 20 Hz. **Tiered** sends up to eight nearest or highest-risk aircraft at 20 Hz, the next 16 at 10 Hz and the remainder at 2 Hz. With aligned schedules at 64 pilots, each recipient gets 8 records on ten ticks, 24 on eight and 63 on two each second.

For the first 16-pilot public test at full rate, reserve about 2.09 Mbit/s and 52.53 GiB for 60 occupied hours, plus headroom and other traffic. See the [model and peak bursts](evidence.md). The last column uses the DigitalOcean plan above, with the VM provisioned for the full 30 days.

| Pilots | Full Mbps | Tiered Mbps | Tiered GiB, 2 h/day | Tiered GiB, 24 h/day | USD at 24 h/day, full / tiered |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 16 | 2.09 | 1.66 | 42 | 501 | 6.00 / 6.00 |
| 32 | 8.60 | 4.84 | 122 | 1,461 | 21.96 / 10.61 |
| 64 | 34.90 | 11.45 | 288 | 3,456 | 101.30 / 30.56 |

Compute `GiB = bytes/second × occupied hours × 3,600 / 2^30` before rounding. [DigitalOcean](https://docs.digitalocean.com/platform/billing/bandwidth/) charges USD 0.01 per outbound GiB over the team allowance. At 64 pilots, two hours of tiered flight daily use about 29% of the full allowance. Short-lived VMs accrue only 1,000/672 GiB per hour until the monthly allowance is reached. [Powering off](https://docs.digitalocean.com/products/droplets/details/pricing/) still incurs rent.

Sum across rooms and occupancy intervals. Allow extra for joins, control, acknowledgments and reconnects. With 64 pilots continuously at full rate, flight updates alone reach 11.31 TB in 30 days, exceeding Oracle's free allowance.

## Other services

- [Cloudflare Workers](https://developers.cloudflare.com/workers/reference/protocols/) can serve HTTPS room discovery. HTTP/3 support and [published Tunnel routes](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/routing-to-tunnel/protocols/) do not expose a custom public QUIC listener. [Spectrum UDP](https://developers.cloudflare.com/spectrum/) requires an Enterprise plan and paid add-on.
- [Durable Objects](https://developers.cloudflare.com/durable-objects/platform/pricing/) with [WebSockets over TCP](https://www.rfc-editor.org/rfc/rfc6455.html) can delay fresh updates behind lost data. Free includes 100,000 requests and 13,000 GB-s per day. At 20 incoming messages per pilot per second, the 20-to-1 billing ratio implies roughly 104, 52 or 26 minutes per day for 16, 32 or 64 pilots before other requests. At 64 pilots, the modeled 1,280 incoming messages/s also justify a load test against [per-object throughput guidance](https://developers.cloudflare.com/durable-objects/best-practices/rules-of-durable-objects/). Over 30 continuous days, [Workers Paid](https://developers.cloudflare.com/workers/platform/pricing/) and one object would cost about USD 29.75 for the subscription and messages alone (USD 5 plus 165 million billable requests at USD 0.15 per million after allowance and rounding).
- [Steam Datagram Relay](https://partner.steamgames.com/doc/features/multiplayer/steamdatagramrelay) requires a game distributed on Steam and Steamworks integration. The open-source sockets library alone grants no relay access. Budget separately for dedicated hosting.

**When Cloudflare helps.** Keep live occupancy and seat transactions on the relay. If the project needs a changeable list of regions, serve a small signed manifest over HTTPS. Refresh only when opening Online, cache for ten minutes and use bounded backoff. At 2,000 users opening the browser ten times per day this is at most 20,000 requests before retries and other account traffic. Compare with the [Workers Free daily limit](https://developers.cloudflare.com/workers/platform/limits/) of 100,000. On failure use an unexpired trusted list or a still-valid shipped endpoint. Never allow directory failure to bypass admission. No Durable Object is necessary for the first window.

## Run or pause

Open a test when external clients can join, load tests meet room targets and costs fit the budget. Track actual outbound bytes against the provider meter. Pause new joins if queues grow, the service becomes unstable or projected usage exceeds budget. Reduce occupancy or move the relay before reopening.
