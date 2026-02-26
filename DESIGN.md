# Hybrid Research Agent — Design Document

**Author:** Lang Gui
**Date:** February 25, 2026
**Status:** v1.0 — Implementation complete, seeking open-source feedback

---

## What This Is

A research agent architecture for Claude Code that produces higher-quality research by combining **semantic search** (Exa) and **keyword search** (Brave + Firecrawl) in a parallel pipeline with structured merging, reranking, and iterative reflection. It runs as a custom agent definition (`.claude/agents/researcher.md`) and can be dropped into any Claude Code project.

The agent doesn't just search — it **decomposes** questions, **searches from multiple angles** using complementary tools, **merges and scores** results by provenance, and **reflects on gaps** before producing output. Every technique is grounded in production systems (OpenAI Deep Research, Google Gemini) and academic research (STORM, RRF).

---

## The Problem

Most AI research agents have a fundamental flaw: **they use one search tool per query and call it done.** This creates two failure modes:

1. **Semantic search alone misses precision.** Tools like Exa understand intent ("find me articles about real-time database comparisons") but can miss exact terms, niche content, and very recent pages. A semantic search for "CUDA error 719" returns conceptually related GPU debugging articles — not the specific error fix you need.

2. **Keyword search alone misses breadth.** Tools like Brave match keywords literally. Searching "best database for analytics" only finds pages that use those exact words — missing articles that discuss the same topic using different terminology ("OLAP engine comparison", "data warehouse benchmarks").

Neither search modality covers the full information space. Production search engines (Elasticsearch, Weaviate, Pinecone, Qdrant) solved this years ago with **hybrid search** — combining vector/semantic and BM25/keyword retrieval. But most AI agents still pick one tool and hope for the best.

**The second problem is effort calibration.** Not every question deserves 20 searches. Asking "What version of Python does LangGraph require?" should take 2 searches, not 15. But most agents either under-search everything (one search and done) or over-search everything (fixed 10-search minimum). Neither matches how experienced human researchers work — they naturally calibrate effort to complexity.

---

## Design Decisions

### 1. Hybrid Parallel Pipeline (Exa || Brave+Firecrawl → Merge)

**Decision:** For medium and high effort research, run semantic search (Exa) and keyword search (Brave + Firecrawl) in parallel on the same topic, then merge results.

**Why this design:**

The core insight comes from information retrieval research: semantic and keyword search have **complementary failure modes**. When one misses, the other often catches it. This isn't theoretical — it's how every major vector database implements search in production:

- Elasticsearch added hybrid search combining BM25 + kNN in 2023, then weighted RRF in Sep 2025 [1]
- Weaviate, Qdrant, and Chroma all support hybrid retrieval natively [2]
- The ACM TOIS paper on fusion functions confirms hybrid consistently outperforms either modality alone [3]

**Why parallel, not sequential:** We considered running Exa first, then using its results to inform Brave queries (adaptive pipeline). This is smarter but slower — you can't start Brave until Exa finishes. Since our priority is quality > API budget > speed, we chose parallel execution for the initial search round, with sequential targeted follow-ups in the reflection loop. This gives us the best of both: fast initial coverage + smart follow-ups.

**Why not just use one better tool?** The AIMultiple benchmark (Dec 2025) showed the top 4 search APIs — Brave (14.89), Firecrawl (14.58), Exa (14.39), Parallel (14.21) — are statistically tied in quality [4]. No single tool dominates. The differentiation is in their **type of strength**: Exa for semantic understanding, Brave for keyword precision, Firecrawl for deep content extraction. Combining complementary strengths beats choosing the "best" single tool.

**Alternative considered:** Adding Parallel Search API as a fourth pipeline for complex multi-hop queries (it scores highest on deep research benchmarks at 72.6% on DeepSearchQA vs 66.1% for Gemini Deep Research [5]). Deferred because its 13.6s latency makes it impractical for interactive use, and our three-tool stack already achieves Tier 1 quality.

---

### 2. Effort Tiers (🟢 Low / 🟡 Medium / 🔴 High)

**Decision:** Before any searching, classify the query into one of three effort tiers that determine which techniques are applied, how many searches to run, and what output format to use.

**Why this design:**

Human researchers naturally calibrate effort to the question. A simple factual lookup gets a quick Google search. A career decision gets hours of deep research. AI agents need the same calibration — but they won't do it unless explicitly instructed.

The tier system prevents two costly mistakes:
- **Over-researching simple questions** — wasting API calls and the user's time running 15 searches for "What's the Python version requirement?"
- **Under-researching complex questions** — giving a shallow answer to "Research this company before my interview" because the default is 3 searches

Each tier specifies:
- **Which techniques apply** (🟢 skips everything, 🟡 gets the full pipeline, 🔴 adds multi-perspective questioning)
- **Search budget** (2-4 / 5-10 / 10-20 searches)
- **Output format** (quick answer / standard report / full report with detailed analysis)
- **Stop conditions** (when to stop searching)

**Why three tiers, not two or five?** Three maps to natural categories: factual lookup, focused comparison, deep investigation. Two would force too much into one bucket. Five would create decision paralysis and be hard to teach the model. Three hits the sweet spot where each tier is clearly distinct.

**Why allow reclassification?** The initial tier is a best guess based on the query text. Once searching starts, the agent may discover the topic is simpler or more complex than expected. Rigid tier assignment would force wasteful searches (staying at 🔴 when the answer was found on search #2) or inadequate depth (staying at 🟢 when sources conflict). The reclassification rule — "escalate if complexity increases, de-escalate if a primary source answers cleanly" — mirrors how human researchers adjust mid-task.

---

### 3. Query Decomposition Before Search

**Decision:** For 🟡 and 🔴, decompose the research question into 3-7 focused sub-questions before running any searches. Route each sub-question to the pipeline best suited for it.

**Why this design:**

This is the single most impactful technique in the architecture. Every state-of-the-art research system uses it:

- **OpenAI Deep Research** "breaks down the query into smaller sub-questions" [6]
- **Google Gemini Deep Research** plans queries as a DAG (directed acyclic graph) of sub-tasks [7]
- **STORM** (Stanford) generates multi-perspective questions before searching [8]
- **Parallel Task API** achieves 72.6% on DeepSearchQA using structured multi-step decomposition [5]

The reason is simple: **broad queries yield broad (mediocre) results.** "Compare Postgres vs MongoDB for real-time analytics" returns generic comparison articles. But decomposing into "Postgres write throughput benchmarks", "MongoDB time-series performance 2025", "Postgres vs MongoDB latency at scale" yields targeted, high-quality results for each specific facet.

**Sub-question routing** adds another layer: semantic/exploratory sub-questions go to Exa (which understands intent), while factual/specific sub-questions go to Brave (which matches keywords precisely). This ensures each tool is used for what it's best at.

**For 🔴 High effort, we add dependency graphs:** Some sub-questions depend on others. "What is X?" must be answered before "How does X compare to Y?" Modeling this as a dependency graph (inspired by Google Gemini's DAG planning) ensures the agent doesn't search for comparisons before understanding the basics.

---

### 4. STORM-Style Multi-Perspective Questioning (🔴 Only)

**Decision:** For high effort research, enhance decomposition by generating questions from 2-3 different expert perspectives before searching.

**Why this design:**

STORM (Synthesis of Topic Outlines through Retrieval and Multi-perspective Question Asking) from Stanford's OVAL lab [8] demonstrated a powerful insight: **different framings of the same question retrieve different, complementary information.**

If you're researching "AI search methods", a researcher asks about papers and benchmarks, an engineer asks about API latency and integration complexity, a product manager asks about cost trade-offs and scaling risks. Each perspective surfaces content the others miss.

This is essentially free — it only changes what queries you generate, not how many searches you run. The sub-questions are already happening (via decomposition); multi-perspective questioning just makes them more diverse and comprehensive.

**Why 🔴 only?** For 🟡 Medium effort, the topic is well-scoped enough that a single perspective generates good sub-questions. The overhead of imagining multiple expert viewpoints only pays off when the topic is broad enough to have genuinely different angles — which is the definition of 🔴.

---

### 5. Weighted Reciprocal Rank Fusion (Weighted RRF) for Merging

**Decision:** Merge results from both pipelines using weighted RRF, where the weights depend on the query type (exploratory vs. factual vs. mixed).

**Why this design:**

When you combine results from heterogeneous sources (different APIs, different score distributions), you need a fusion method that:
1. Handles different score scales without normalization
2. Is robust without tuning (works zero-shot)
3. Can optionally weight sources differently

**Reciprocal Rank Fusion (RRF)** meets all three criteria. The formula — `RRF_score(d) = sum(1 / (k + rank_i(d)))` where k=60 — uses **ranks** instead of scores, which naturally handles different scales [3]. It's the default in Elasticsearch, OpenSearch, Chroma, and Weaviate.

**Weighted RRF** (introduced by Elasticsearch in Sep 2025 [1]) extends this: `WRRF_score(d) = sum(w_i / (k + rank_i(d)))`. This lets us weight Exa higher for exploratory queries and Brave higher for factual queries — matching each tool's strength to the query type.

**In practice**, the agent doesn't compute RRF scores numerically. Instead, the weighting is implemented as a **prioritization heuristic**: "When the query is exploratory, lead with Exa findings in your synthesis. When factual, lead with Brave findings." This captures the spirit of weighted RRF in a way an LLM can execute.

**Alternative considered:** Linear combination of scores (`w1 * score_semantic + w2 * score_keyword`). Rejected because it requires score normalization across tools that use completely different scoring systems — fragile and error-prone.

---

### 6. LLM-as-Judge Reranking After Merge

**Decision:** After merging results from both pipelines, score each result on a 1-5 scale across four axes (relevance, authority, recency, directness) and filter out results below 3 before synthesis.

**Why this design:**

Merging brings all results together, but not all results are equally valuable. Without reranking, the synthesis step has to wade through noise alongside signal. Reranking acts as a quality gate.

Three approaches exist for reranking:
1. **Cross-encoder rerankers** (Cohere Rerank 3.5, Jina Reranker v3) — highest quality, but adds a separate API dependency and latency [9]
2. **ColBERT / late interaction models** — faster, pre-computable, but requires infrastructure [10]
3. **LLM-as-judge** — uses the LLM already in the loop to score results [4]

We chose **LLM-as-judge** because:
- The LLM is already running — no additional API dependency
- It's the most flexible — can incorporate task-specific relevance criteria
- It's validated in production — the AIMultiple benchmark used GPT-5.2 as an LLM judge for its search API evaluations [4]
- For a research agent, the overhead of a few scoring prompts is negligible compared to the search budget

The 4-axis scoring (relevance, authority, recency, directness) makes the evaluation structured and consistent rather than a vibes-based "is this good?" check.

---

### 7. Search-Reflect-Search Loop (Iterative Retrieval)

**Decision:** After the initial search round and reranking, the agent reflects on what it found, identifies gaps, generates follow-up queries, and loops back for another round. 🟡 gets 1-2 iterations, 🔴 gets 2-3.

**Why this design:**

The comprehensive survey paper on autonomous research agents [11] found that **iterative retrieval consistently outperforms single-shot retrieval**, and that **"performance improves nearly linearly with test-time compute"** — meaning more search iterations directly translate to better results, up to a point of diminishing returns.

The key insight: the agent doesn't know what it's missing until it sees what it found. A first pass might cover 70% of the topic. Reflecting on the results reveals the 30% gap. A targeted follow-up pass fills most of that gap. This is the **Plan-Search-Verify** loop that dominates production deep research systems.

**Why explicit reflection, not just "search more"?** Without structured reflection, additional searches tend to find more of the same content (diminishing returns). The reflection checklist — "Are all sub-questions answered? Any single-source claims? Any conflicts? Any gaps?" — forces targeted follow-ups rather than redundant re-searching.

**Why cap iterations?** Unlimited iteration would consume the entire search budget on loop 1 of a multi-topic investigation. The caps (1-2 for 🟡, 2-3 for 🔴) plus explicit stop conditions prevent runaway loops while still allowing the agent to improve its coverage.

---

### 8. Parent Handles Clarification, Agent is Pure Executor

**Decision:** The researcher agent never talks to the user. For 🟡 and 🔴 queries, the parent Claude asks up to 2 clarifying questions, then dispatches the researcher with a refined prompt.

**Why this design:**

We considered two options:
- **(A)** Add `AskUserQuestion` to the researcher's tools — it asks the user directly
- **(B)** Parent asks, then dispatches — clean separation of concerns

We chose **(B)** for three reasons:

1. **Portability.** Custom agents using `AskUserQuestion` may not work consistently across all Claude Code setups. A pure executor pattern is universally reliable.

2. **Turn budget.** The researcher has `maxTurns: 30`. Each clarification exchange consumes 2-4 turns. With a 30-turn budget, that's 10-15% of capacity lost before any searching starts.

3. **Separation of concerns.** The parent model is already excellent at conversation and clarification — that's a core LLM strength. The researcher's value is in systematic multi-tool search and synthesis — something LLMs don't do well by default. Each component does what it's best at.

**Why up to 2 questions, not more?** Two questions are enough to disambiguate most vague queries (scope + success criteria). More than two feels like the agent is stalling instead of helping.

---

## Architecture Summary

```
User Query
    ↓
Parent Agent
    ├─ Classify effort tier (🟢🟡🔴)
    ├─ 🟡🔴: Ask up to 2 clarifying questions
    └─ Dispatch to Researcher with refined prompt
                    ↓
         ┌──────────────────┐
         │  RESEARCHER AGENT │
         │  (Pure Executor)  │
         └────────┬─────────┘
                  ↓
         1. Classify & Scope
                  ↓
         2. Decompose (🟡🔴)
            ├─ 3-7 sub-questions
            ├─ Route to Exa / Brave
            └─ 🔴: Multi-perspective (STORM)
                  ↓
         3. Parallel Search
            ├─ Pipeline A: Exa (semantic)
            └─ Pipeline B: Brave + Firecrawl (keyword)
                  ↓
         4. Merge (Weighted RRF)
            ├─ Deduplicate
            ├─ Weight by query type
            ├─ Score confidence by provenance
            └─ Flag conflicts
                  ↓
         5. Rerank (LLM-as-Judge, 🟡🔴)
            ├─ Score 1-5: relevance, authority, recency, directness
            └─ Filter out < 3
                  ↓
         6. Reflect & Loop (🟡🔴)
            ├─ Check coverage gaps
            ├─ Identify weak claims
            ├─ Generate follow-up queries
            └─ Loop back to step 3 if needed
                  ↓
         7. Synthesize → Save → Report
```

---

## References

[1] Elasticsearch Labs. "Weighted Reciprocal Rank Fusion (RRF)." September 2025. https://www.elastic.co/search-labs/blog/weighted-reciprocal-rank-fusion-rrf

[2] Chroma Docs. "Hybrid Search with RRF." https://docs.trychroma.com/cloud/search-api/hybrid-search — Also: Weaviate, Qdrant, OpenSearch all implement hybrid retrieval natively.

[3] ACM Transactions on Information Systems. "An Analysis of Fusion Functions for Hybrid Retrieval." https://dl.acm.org/doi/10.1145/3596512

[4] AIMultiple. "Agentic Search Benchmark 2026." February 2026. https://aimultiple.com/agentic-search — 100 queries, 4,000 results evaluated by GPT-5.2 judge with 10% human verification.

[5] Parallel. "DeepSearchQA Results." December 2025. https://parallel.ai/blog/deepsearch-qa — 72.6% on DeepSearchQA benchmark.

[6] OpenAI. "Introducing Deep Research." https://openai.com/index/introducing-deep-research/

[7] Google. "DeepSearchQA: 900 Multi-Step Research Tasks." Referenced in arxiv survey [11].

[8] Stanford OVAL Lab. "STORM: Synthesis of Topic Outlines through Retrieval and Multi-perspective Question Asking." https://github.com/stanford-oval/storm — Also: Co-STORM (2024) extension for collaborative discourse.

[9] Cohere. "Rerank 3.5 Announcement." December 2024. https://cohere.com/blog/rerank-3pt5

[10] Jina AI. "Reranker v3: Last but Not Late Interaction." September 2025. https://arxiv.org/abs/2509.25085

[11] arxiv. "Deep Research: A Survey of Autonomous Research Agents." 2508.12752. https://arxiv.org/html/2508.12752v1 — Comprehensive survey covering STORM, Search-o1, WebPilot, DeepResearcher, AutoGLM, Kimi-Researcher, AgentSquare.

[12] OpenSearch. "Reciprocal Rank Fusion for Hybrid Search." https://opensearch.org/blog/introducing-reciprocal-rank-fusion-hybrid-search/

[13] Assembled Engineering Blog. "Better RAG Results with Reciprocal Rank Fusion and Hybrid Search." https://www.assembled.com/blog/better-rag-results-with-reciprocal-rank-fusion-and-hybrid-search

[14] Exa AI. "Exa vs Tavily Benchmark." February 2026. https://exa.ai/versus/tavily

[15] Bloomberg. "Nebius Agrees to Buy AI Agent Search Company Tavily for $275 Million." February 2026.

---

## Open Source Distribution & Application Ideas

### The Core Asset

What we've built is a **research methodology encoded as an agent prompt** — specifically, a `.claude/agents/researcher.md` file. It's ~560 lines of structured instructions that turn a general-purpose LLM into a systematic researcher. The value isn't in any code — it's in the **design decisions, the pipeline architecture, and the technique composition.**

This is inherently portable. Anyone with Claude Code and the right MCP servers (Exa, Brave, Firecrawl) can drop this file into their project and immediately get a better research agent.

### Distribution Strategy

**Option 1: GitHub Repo — "awesome-claude-agents" / "deep-researcher"**

The simplest path. A repo containing:
```
deep-researcher/
├── researcher.md              # The agent definition (drop into .claude/agents/)
├── DESIGN.md                  # This document — the thinking behind the design
├── research/                  # Example research outputs
│   └── ai-search-methods-2026.md
├── setup.md                   # How to get Exa, Brave, Firecrawl MCP servers configured
├── CHANGELOG.md               # Version history of the agent prompt
└── examples/
    ├── low-effort-example.md  # What a 🟢 output looks like
    ├── medium-effort-example.md
    └── high-effort-example.md
```

**Pros:** Zero infrastructure. Anyone can clone and use immediately. The design doc differentiates it from random prompt dumps.
**Cons:** No discoverability beyond GitHub stars. Manual setup.

**Option 2: Claude Code Agent Marketplace / Registry**

If Claude Code builds an agent marketplace (likely, given the `.claude/agents/` convention), this could be a published agent. Users would install it like:
```bash
claude agent install deep-researcher
```

**Pros:** Discoverability, version management, easy install.
**Cons:** Depends on Anthropic shipping this feature. Doesn't exist yet.

**Option 3: Framework-Agnostic Package**

Extract the methodology into a framework-agnostic specification that could be implemented in:
- Claude Code (current implementation)
- LangChain / LangGraph
- CrewAI
- AutoGen
- OpenAI Assistants API
- Any agent framework

This would be a **spec + reference implementations** repo. The spec defines the pipeline (decompose → parallel search → merge → rerank → reflect → synthesize), and each implementation adapts it to the framework's primitives.

**Pros:** Massive reach. Framework-agnostic research is rare.
**Cons:** Significant effort to maintain multiple implementations.

### Application Ideas

**Idea 1: Research-as-a-Service CLI**

A standalone CLI tool that wraps the research agent:
```bash
npx deep-research "Compare Postgres vs MongoDB for real-time analytics"
```

Under the hood, it:
1. Classifies effort tier
2. Asks clarifying questions (interactive mode) or uses defaults (batch mode)
3. Runs the hybrid pipeline via API calls to Exa, Brave, Firecrawl
4. Produces a structured markdown report

**Why this is interesting:** No AI coding tools required. Just a CLI. The "AI search" space has tools like Perplexity and Gemini Deep Research, but nothing that's open-source, composable, and outputs structured markdown instead of chat responses.

**Monetization:** Free for 🟢, rate-limited for 🟡, paid for 🔴 (or BYO API keys).

**Idea 2: Research Agent Framework**

A Python/TypeScript library that implements the pipeline as composable components:
```python
from deep_researcher import Pipeline, Decomposer, HybridSearcher, Merger, Reranker, Reflector

pipeline = Pipeline(
    decomposer=Decomposer(max_questions=5),
    searcher=HybridSearcher(
        semantic=ExaSearch(api_key="..."),
        keyword=BraveSearch(api_key="..."),
        reader=FirecrawlReader(api_key="...")
    ),
    merger=WeightedRRFMerger(),
    reranker=LLMJudgeReranker(model="claude-sonnet-4-6"),
    reflector=Reflector(max_iterations=2)
)

report = pipeline.run("Compare Postgres vs MongoDB for real-time analytics")
```

**Why this is interesting:** Pluggable components. Swap Exa for Tavily, Brave for Serper, the LLM reranker for Cohere Rerank. The architecture is the value, not the specific tools.

**Idea 3: "Research Buddy" — VS Code / Cursor Extension**

An IDE extension that adds a `/research` command. Highlight a question in a comment or doc, run `/research`, and it:
1. Opens a side panel showing the research pipeline in progress
2. Shows which sub-questions are being searched
3. Shows results flowing in from both pipelines
4. Produces a markdown report in a new tab

**Why this is interesting:** Brings deep research into the developer workflow. Instead of leaving your IDE to Google things, research happens in-context.

**Idea 4: Research Quality Benchmark**

Build a benchmark dataset of research questions with known-good answers, and use it to:
1. Evaluate different research agent configurations (number of searches, which tools, which techniques)
2. A/B test changes to the pipeline
3. Publish leaderboard results

**Why this is interesting:** Right now, there's no standardized way to measure research agent quality. Building the benchmark alongside the agent creates a moat — you can prove your approach works, not just claim it.

**Idea 5: Collaborative Research Platform**

A web app where multiple users can:
1. Submit research questions
2. See the agent's pipeline executing in real-time
3. Annotate and correct findings
4. Build a shared research knowledge base
5. Fork and modify other users' research reports

Think "Google Docs meets Perplexity meets GitHub" — collaborative, transparent, version-controlled research.

### Recommended Starting Point

**Start with Option 1 (GitHub repo) + Idea 1 (CLI tool).**

The GitHub repo is zero-effort to ship and validates whether anyone cares. The CLI tool is a natural next step that makes the agent accessible without Claude Code. Together, they create a pipeline:

1. **Week 1:** Ship the GitHub repo with the agent definition + this design doc
2. **Week 2-3:** Build the CLI wrapper (could be a weekend project with existing APIs)
3. **Month 2:** Based on GitHub stars / feedback, decide whether to pursue the framework (Idea 2) or the extension (Idea 3)

The design doc is the differentiator. Most "awesome prompts" repos are prompt dumps with no explanation. This repo explains **why** every design decision was made, backed by references. That's what makes people trust it and contribute.
