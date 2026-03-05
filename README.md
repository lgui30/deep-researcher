<p align="center">
  <h1 align="center">deep-researcher</h1>
  <p align="center">
    A hybrid search research agent for Claude Code.<br/>
    Combines semantic + keyword search. Sees what neither catches alone.
  </p>
</p>

<p align="center">
  <a href="#install">Install</a> &nbsp;&bull;&nbsp;
  <a href="#how-it-works">How It Works</a> &nbsp;&bull;&nbsp;
  <a href="#live-status-bar">Status Bar</a> &nbsp;&bull;&nbsp;
  <a href="DESIGN.md">Design Doc</a>
</p>

---

```
🔴 Searching ━━━━━━━━ 7/15 │ Exa ✓ Brave ··· Tavily ✓ │ Session ━━──── 16% │ Context ━━━━━─── 46%
```

> Most research agents use **one** search tool per query. This one uses **three** — in parallel — and merges the results using techniques from OpenAI Deep Research, Stanford STORM, and Elasticsearch.

---

## The Problem

Semantic search and keyword search fail in opposite ways:

```
"CUDA error 719"
├── Semantic (Exa):  Returns GPU debugging tutorials        ← wrong
└── Keyword (Brave): Returns the exact StackOverflow fix    ← right

"tools for building AI agents in 2026"
├── Semantic (Exa):  Finds relevant articles using any phrasing  ← right
└── Keyword (Brave): Misses articles that say "LLM frameworks"   ← wrong
```

**deep-researcher runs both and merges the results.** This is how Elasticsearch, Pinecone, and Weaviate work internally. We just brought it to Claude Code.

---

## Install

```bash
git clone https://github.com/lgui30/deep-researcher.git
cd deep-researcher
bash install.sh
```

**What it does:**
1. Copies `researcher.md` → `~/.claude/agents/`
2. Installs progress tracking hook → `~/.claude/hooks/`
3. Wires the live status bar into Claude Code
4. Checks your MCP server config

**Manual install** — just copy one file:
```bash
cp researcher.md ~/.claude/agents/researcher.md
```
For the live status bar, also copy `research_progress_hook.py` → `~/.claude/hooks/` and add the SubagentStart hook to `~/.claude/settings.json`. See `install.sh` for details.

### Prerequisites

- [Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI
- Python 3.6+ (for the status bar overlay)
- Three MCP servers: **Brave Search**, **Exa**, **Firecrawl** ([setup guide](#mcp-server-setup))
- Optional: **Tavily** MCP server for supplemental AI-native search ([setup guide](#mcp-server-setup))

---

## How It Works

### 1. Effort Tiers — Don't Over-Research Simple Questions

Before searching, the agent classifies the question:

| | 🟢 Low | 🟡 Medium | 🔴 High |
|---|---|---|---|
| **When** | "What version of Python does X need?" | "Compare Postgres vs MongoDB" | "Research this company before my interview" |
| **Searches** | 2-4 | 5-10 | 10-20 |
| **Pipeline** | Single best tool | Full hybrid | Full hybrid + STORM perspectives |
| **Output** | Answer + source link | Structured report | Full report with analysis |

### 2. Hybrid Parallel Pipeline

For 🟡 and 🔴 queries, both search engines run simultaneously:

```
                    Query
                      │
              ┌───────┴───────┐
              ↓               ↓
      ┌──────────────┐ ┌──────────────┐
      │  Pipeline A  │ │  Pipeline B  │
      │     Exa      │ │ Brave + Fire │
      │  (semantic)  │ │  (keyword)   │
      └──────┬───────┘ └──────┬───────┘
              └───────┬───────┘
                      ↓
              Merge (Weighted RRF)
                      ↓
              Rerank (LLM-as-Judge)
                      ↓
              Reflect → Gaps? ──→ Loop back
                      ↓
                  Synthesize
```

### 3. What Makes It Better

| Technique | What | Why |
|-----------|------|-----|
| **Query Decomposition** | Breaks "Compare X vs Y" into 5+ focused sub-questions | Targeted queries yield 30-50% better results than broad ones |
| **Weighted RRF** | Weights Exa higher for exploratory queries, Brave for factual | Each tool gets priority where it's strongest |
| **LLM-as-Judge** | Scores every result 1-5 on relevance, authority, recency, directness | Filters noise before synthesis — no extra API needed |
| **Reflect Loop** | After merging, checks for gaps and runs follow-up searches | "Performance improves nearly linearly with search iterations" |
| **Multi-Perspective** | For 🔴: asks the question from researcher, engineer, and PM viewpoints | Different framings retrieve different content (STORM) |

### 4. Confidence Tracking

Every finding tracks **which pipeline found it**:

```markdown
- Redis outperforms Postgres for real-time leaderboards
  → High confidence (cross-pipeline) — Exa + Brave both found this

- MongoDB 8.0 added columnar storage
  → Medium confidence (Exa only) — single pipeline, 2 sources

- ScyllaDB handles 1M writes/sec
  → Low confidence (single source) — needs verification
```

Claims found by **both** pipelines independently = highest confidence.

---

## Live Status Bar

When the researcher runs, your Claude Code status bar shows pipeline progress in real-time:

```
🟡 Starting    ──────── 0/10                                    # Agent spawned
🟡 Searching   ━━━───── 3/10 │ Exa ··· Brave ··· Tavily ···    # All pipelines active
🟡 Searching   ━━━━━━── 7/10 │ Exa ··· Brave ··· Tavily ✓      # Tavily done first
🟡 Saving      ━━━━━━━━ 8/10 │ Exa ✓   Brave ✓   Tavily ✓      # Writing report
🟡 Done        ━━━━━━━━ 8/10 │ Exa ✓   Brave ✓   Tavily ✓  ✔   # Complete
```

**How it works:** Uses [Claude Code hooks](https://docs.anthropic.com/en/docs/claude-code/hooks) to automatically track progress — no extra instructions needed in the agent prompt. The `PostToolUse` hook fires after every search tool call, counting Exa and Brave usage and updating pipeline status in real-time.

Works alongside **[claude-pulse](https://github.com/NoobyGains/claude-pulse)** — research progress prepends to your normal session/context metrics. When no research is running, status bar shows pulse as usual.

---

## Output

### 🟢 Quick Answer
```
Python 3.11+ is required for LangGraph.

Source: LangGraph Installation Docs — Jan 2026, official docs
```

### 🟡 Standard Report
```markdown
# Research: Postgres vs MongoDB for Real-Time Analytics

**Effort:** 🟡 Medium (8 searches: 4 via Exa, 4 via Brave+Firecrawl)
**Confidence:** High

## Key Findings
- Postgres with TimescaleDB handles analytical queries 5-10x faster
  → High confidence (cross-pipeline) — Exa + Brave
- MongoDB 8.0 columnar storage narrows the gap for time-series
  → Medium confidence (Exa only)

## Sources
| # | Source | Pipeline | Authority |
|---|--------|----------|-----------|
| 1 | TimescaleDB Benchmarks | Both | Official docs |
| 2 | MongoDB 8.0 Release Notes | Exa | Official blog |

## Open Questions
- How does ScyllaDB compare for write-heavy workloads?
```

### 🔴 Full Report

Full deep dive with detailed analysis, multi-perspective coverage, conflict documentation, and recommendations. See [`examples/`](examples/) for a real 25-source research report.

---

## Architecture

> Every design decision is explained with reasoning, alternatives considered, and academic references in **[DESIGN.md](DESIGN.md)**.

**Key decisions:**

1. **Hybrid parallel** — Exa + Brave+Firecrawl run simultaneously. Based on how production vector databases combine semantic + keyword retrieval.

2. **Pure executor** — The researcher never talks to the user. Parent Claude asks up to 2 clarifying questions for 🟡🔴, then dispatches. Clean separation of concerns.

3. **Weighted RRF** — [Reciprocal Rank Fusion](https://dl.acm.org/doi/10.1145/3596512) handles different score scales without normalization. Weights adjust by query type.

4. **Reflect loop** — After initial search, the agent identifies gaps and runs targeted follow-ups. ["Performance improves nearly linearly with additional search iterations"](https://arxiv.org/html/2508.12752v1).

---

## MCP Server Setup

The agent needs three MCP servers. Add to your Claude Code config (`~/.claude.json` or project `.mcp.json`):

<details>
<summary><b>Brave Search</b> — keyword search + search operators</summary>

```json
{
  "brave-search": {
    "command": "npx",
    "args": ["-y", "@anthropic-ai/brave-search-mcp@1.x"],
    "env": { "BRAVE_API_KEY": "your-key" }
  }
}
```
API key: [brave.com/search/api](https://brave.com/search/api/) (free tier available)
</details>

<details>
<summary><b>Exa</b> — semantic search + full page content</summary>

```json
{
  "exa": {
    "command": "npx",
    "args": ["-y", "exa-mcp-server@1.x"],
    "env": { "EXA_API_KEY": "your-key" }
  }
}
```
API key: [exa.ai](https://exa.ai/) (free tier available)
</details>

<details>
<summary><b>Firecrawl</b> — full page reader for Brave results</summary>

```json
{
  "firecrawl": {
    "command": "npx",
    "args": ["-y", "firecrawl-mcp@1.x"],
    "env": { "FIRECRAWL_API_KEY": "your-key" }
  }
}
```
API key: [firecrawl.dev](https://firecrawl.dev/) (free tier available)
</details>

<details>
<summary><b>Tavily</b> — AI-native search (optional, supplemental pipeline)</summary>

```json
{
  "tavily": {
    "command": "npx",
    "args": ["-y", "tavily-mcp@latest"],
    "env": { "TAVILY_API_KEY": "your-key" }
  }
}
```
API key: [app.tavily.com](https://app.tavily.com/) (1,000 free credits/month)
</details>

---

## File Structure

```
deep-researcher/
├── researcher.md              # The agent — drop into ~/.claude/agents/
├── research_progress_hook.py  # Hook script — auto-tracks pipeline progress
├── research_overlay.py        # Status bar overlay — renders progress in statusline
├── install.sh                 # One-command installer
├── test_status_bar.py         # Test script to simulate pipeline stages
├── DESIGN.md                  # Why every decision was made (15 references)
├── examples/                  # Real research output samples
├── LICENSE                    # MIT
└── README.md
```

## References

Built on research from:

- **[STORM](https://github.com/stanford-oval/storm)** — Stanford's multi-perspective research agent
- **[RRF](https://dl.acm.org/doi/10.1145/3596512)** — ACM paper on hybrid retrieval fusion
- **[Weighted RRF](https://www.elastic.co/search-labs/blog/weighted-reciprocal-rank-fusion-rrf)** — Elasticsearch Labs, Sep 2025
- **[Research Agent Survey](https://arxiv.org/html/2508.12752v1)** — Comprehensive survey of autonomous research agents
- **[AIMultiple Benchmark](https://aimultiple.com/agentic-search)** — Independent search API comparison, Dec 2025

Full list of 15 references in [DESIGN.md](DESIGN.md).

## Contributing

PRs welcome. High-impact areas:

- **Framework ports** — LangChain, CrewAI, AutoGen implementations
- **New backends** — Perplexity Sonar, Parallel API adapters
- **Benchmarks** — Test suite of research questions with known-good answers
- **Status bar themes** — Visual options for the progress overlay

## License

MIT
