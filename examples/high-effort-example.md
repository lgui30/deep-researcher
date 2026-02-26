# Research: AI-Powered Search & Research Methods for Agents (2025-2026)

**Date:** February 25, 2026
**Query:** Current state of AI search tools, retrieval techniques, and research agent architectures -- what to add/change in a hybrid search research agent using Exa + Brave + Firecrawl
**Confidence:** High (multiple independent sources, benchmarks, survey papers)
**Tools used:** Exa (14 queries), Brave (4 queries), Firecrawl (4 scrapes/extracts) -- 22 total queries across 3 tools

---

## Executive Summary

The AI search API landscape has consolidated rapidly in 2025-2026. The top 4 APIs (Brave, Exa, Firecrawl, Parallel) are statistically indistinguishable in quality, but differ dramatically in latency (669ms to 13.6s) and pricing. The biggest actionable improvements for a hybrid search agent are: (1) add a reranking step after merge using Cohere Rerank 3.5 or an LLM-as-judge, (2) implement query decomposition before searching, (3) add iterative retrieval with a "search-reflect-search again" loop, and (4) consider adding Perplexity Sonar for speed-critical queries. Reciprocal Rank Fusion (RRF) is the proven default for merging results from heterogeneous sources.

---

## Area 1: Search Tools & APIs

### The Current Landscape (Feb 2026)

The market has evolved from "traditional SERP APIs" to "AI-native search APIs" purpose-built for agent consumption. Key event: **Bing Search APIs were discontinued August 2025**, forcing mass migration. Tavily was **acquired by Nebius for $275M** in February 2026, signaling the value of this space.

### Tier List (Based on Independent Benchmarks)

**Tier 1 -- Statistically Tied for Quality (Agent Score 14-15/25):**

| API | Agent Score | Latency (avg) | Price per 1K | Best For |
|-----|-------------|---------------|-------------|----------|
| **Brave Search** | 14.89 | 669ms | $5-9 | Speed + quality balance, independent index |
| **Firecrawl** | 14.58 | 1,335ms | ~$0.14-0.71/page | Deep content extraction, JS-rendered pages |
| **Exa** | 14.39 | ~1,200ms | $5-15 | Semantic research, Find Similar, code/people search |
| **Parallel Search Pro** | 14.21 | 13,600ms | Custom | Highest accuracy on deep research benchmarks |

**Tier 2 -- Slightly Below (Agent Score 13-14/25):**

| API | Agent Score | Latency (avg) | Price per 1K | Best For |
|-----|-------------|---------------|-------------|----------|
| **Tavily** | 13.67 | 998ms | $6.67 | RAG pipelines, LangChain integration, clean citations |
| **Parallel Search Base** | 13.50 | 2,900ms | Custom | Lower cost Parallel option |

**Tier 3 -- Noticeable Quality Gap:**

| API | Agent Score | Latency (avg) | Price per 1K | Best For |
|-----|-------------|---------------|-------------|----------|
| **Perplexity Sonar** | 12.96 | 11,000ms+ | $5 | Pre-synthesized answers, citation-rich |
| **SerpAPI** | 12.28 | 2,400ms | $15 | Multi-engine support, legacy integration |

*Source: AIMultiple benchmark, Dec 2025, 100 queries, 4,000 results evaluated by GPT-5.2 judge with 10% human verification.*

### Individual API Deep Dive

**Exa** -- **Confidence: High** (multiple sources + personal usage data)
- Neural search trained on link prediction, not keyword matching
- Unique features: `Find Similar` (similarity search by URL), category filters (tweet, research_paper, github, company, personal site), dedicated code/people/company search endpoints
- Best semantic accuracy at 94.9% (HuMAI benchmark) but complex multi-step workflow
- Weakness: Rate limited to 5 qps, complex pricing model, 8-12s for research-tier queries
- Exa benchmarks itself at 81% on WebWalker (multi-hop retrieval), vs Tavily at 71%

**Brave Search** -- **Confidence: High**
- Operates its own search index (not Google/Bing wrapper)
- Fastest at 669ms average -- critical for multi-step agent workflows where latency compounds
- Privacy-focused, no tracking
- Weakness: Returns snippets only (~150 words), needs page reader for full content
- Good for: exact keyword matching, site-specific search, quick factual lookups

**Tavily** -- **Confidence: High**
- Purpose-built for LLM/RAG consumption -- returns clean, structured, citation-ready output
- Deep integration with LangChain/LlamaIndex ecosystems
- Now owned by Nebius ($275M acquisition, Feb 2026) -- unclear how this affects independence/pricing
- Weakness: Based on Google search underneath, slightly lower quality than top tier

**Parallel** -- **Confidence: Medium** (newer, fewer independent reviews)
- NEW ENTRANT worth watching. Claims 47% on HLE benchmark vs Exa 24%, Tavily 21%, Perplexity 30%
- 72.6% on DeepSearchQA (beats Gemini Deep Research at 66.1% and OpenAI o1 Pro)
- Purpose-built for AI agents: returns dense, token-efficient excerpts, not snippets or full pages
- Extremely high latency (13.6s) but highest quality for complex multi-hop queries
- Task API for full deep research workflows, not just search

**Perplexity Sonar** -- **Confidence: High**
- Three tiers: Fast (quick), Balanced (default), High (max depth)
- Returns pre-synthesized answers with citations, not raw results
- Good for: getting a quick answer with sources when you don't need raw documents
- Weakness: Very high latency (11s+), returns synthesized text not source documents

**Linkup** -- **Confidence: Medium** (less benchmark data)
- Newer entrant focused on verifiable accuracy and transparent pricing
- Claims developers are choosing it over Perplexity Sonar for predictable costs
- Worth evaluating but less battle-tested

**Serper** -- **Confidence: High**
- Google SERP API wrapper at $0.30/1K -- 375x cheaper than most alternatives
- Returns raw Google results requiring post-processing
- Best for: budget-conscious high-volume use, when you just need Google results programmatically

### Key API Insights

1. **Quality is converging at the top.** The top 4 APIs are statistically indistinguishable in benchmark quality. Differentiation is now on latency, pricing, and specialized features.
2. **Latency matters more than marginal quality.** In a 5-search research workflow, Brave completes in 3s total vs Parallel Pro in 68s. For interactive agents, sub-1s is essential.
3. **The "AI-native" distinction is real.** APIs designed for LLM consumption (Exa, Tavily, Parallel) return fundamentally different outputs than SERP wrappers (Serper, SerpAPI) -- cleaner, more relevant, better structured.
4. **No single API wins everything.** Exa dominates semantic/research queries, Brave dominates speed, Tavily dominates ease-of-integration, Parallel dominates complex multi-hop reasoning.

---

## Area 2: Search & Retrieval Techniques

### Hybrid Search: Combining Semantic + Keyword

**The consensus is clear: hybrid search (combining semantic/vector + keyword/BM25) outperforms either alone.** -- Confidence: High (Elasticsearch, Weaviate, Qdrant, Chroma all implement this, academic papers confirm)

The two main fusion approaches:

**Reciprocal Rank Fusion (RRF):**
- Formula: `RRF_score(d) = sum(1 / (k + rank_i(d)))` where k is typically 60
- Non-parametric -- works without tuning, handles different score scales naturally
- Robust zero-shot performance -- you can combine any retrieval sources without calibration
- Elasticsearch, OpenSearch, Chroma, Weaviate all support it natively
- **This is the recommended default for combining results from heterogeneous sources**

*Source: ACM TOIS paper on fusion functions, Elasticsearch Labs, OpenSearch blog, Assembled engineering blog -- all independently confirm RRF as the strong default.*

**Weighted Linear Combination:**
- Formula: `score(d) = w1 * score_semantic(d) + w2 * score_keyword(d)`
- Requires score normalization (different retrievers use different scales)
- Can outperform RRF when you can tune weights for your specific domain
- Assumption: scores are independently scaled and linearly separable (often not true)

**Weighted RRF (NEW in 2025):**
- Elasticsearch introduced weighted RRF: allows assigning different importance to different retrieval channels
- Best of both worlds: RRF's robustness to scale differences + ability to weight sources
- Formula: `WRRF_score(d) = sum(w_i / (k + rank_i(d)))`
- **This is the recommended approach when you have tuned importance weights for your sources**

*Source: Elasticsearch Labs, Sep 2025.*

**Practical Recommendation:**
> Start with vanilla RRF (k=60). Measure. If you know certain sources are consistently better for certain query types, switch to weighted RRF. Only use linear combination if all your sources output comparable score distributions.

### Reranking Methods

Reranking after initial retrieval is the single highest-impact improvement you can make to search quality. Three approaches:

**1. Cross-Encoder Rerankers (Cohere Rerank 3.5, Jina Reranker v3)**
- Cohere Rerank 3.5 (Dec 2024): Improved reasoning + multilingual. Production-ready API.
- Jina Reranker v3 (Sep 2025): "Last but Not Late Interaction" -- listwise reranking approach
- Pricing: Cohere Rerank at ~$2/1K searches; Jina competitive
- **Highest quality reranking, but adds latency (50-200ms per batch)**
- Ideal for: final ranking before presenting to LLM, enterprise search

**2. ColBERT / Late Interaction Models**
- ColBERT v2, ColBERTv2.0: Token-level interaction between query and document
- Faster than full cross-encoders, can be pre-computed
- Good middle ground between speed and quality
- Available via RAGatouille library for easy integration

**3. LLM-as-Reranker / LLM-as-Judge**
- Use the LLM itself to score/rank results before synthesis
- Three approaches: pointwise (score each doc), pairwise (compare docs), listwise (rank all at once)
- Most flexible -- can incorporate task-specific criteria
- **Best for research agents where you already have an LLM in the loop**
- Cost: Uses LLM tokens, but avoids a separate reranking API
- Example: "Rate each search result 1-5 for relevance to the query: [query]"

*The AIMultiple benchmark used GPT-5.2 as an LLM judge for relevance evaluation, confirming this is a validated production pattern.*

**Practical Recommendation:**
> For a research agent, use a two-stage approach: (1) RRF to merge results from multiple sources, (2) LLM-as-judge to score relevance before including in context. The LLM scoring can be lightweight (pointwise, 1-5 scale) and doubles as quality filtering.

### Query Decomposition / Multi-Step Query Strategies

This is the single most impactful technique for research agent quality. Every major deep research system uses it.

**How it works:**
1. **Decompose**: Break complex query into focused sub-questions
2. **Search**: Run each sub-question as a separate search
3. **Synthesize**: Combine results across sub-questions
4. **Iterate**: Based on gaps, generate follow-up queries

**Evidence this works:**
- OpenAI Deep Research: "breaks down the query into smaller sub-questions"
- Google Gemini Deep Research: Plans queries as a DAG (directed acyclic graph) of sub-tasks
- Parallel Task API: Achieves 72.6% on DeepSearchQA using structured multi-step decomposition
- STORM: Generates multiple perspective questions before searching
- Step-DeepResearch: Identifies "Planning & Task Decomposition" as one of four core atomic capabilities

**Implementation patterns:**
- **Simple decomposition**: LLM generates 3-5 sub-questions from the main query
- **DAG planning**: Build a dependency graph where some questions depend on answers to others
- **Iterative decomposition**: Decompose, search, review gaps, decompose again
- **Perspective-based**: Generate questions from different viewpoints (STORM approach)

*Source: arxiv survey "Deep Research: A Survey of Autonomous Research Agents" (2508.12752), OpenAI blog, Google DeepSearchQA, Step-DeepResearch technical report.*

**Practical Recommendation:**
> Before running any searches, have the LLM decompose the research question into 3-7 focused sub-questions. Run searches for each sub-question independently. After initial results, identify gaps and generate follow-up queries. This alone will dramatically improve research quality.

### How Production Systems Combine Multiple Search Sources

Based on analysis of Perplexity, OpenAI Deep Research, and Gemini Deep Research architectures:

**Common Pipeline:**
1. **Query Understanding**: Parse user intent, identify query type
2. **Query Planning/Decomposition**: Break into sub-queries, build execution plan
3. **Parallel Retrieval**: Hit multiple search APIs simultaneously
4. **Result Fusion**: Merge using RRF or weighted fusion
5. **Reranking**: Cross-encoder or LLM-based relevance scoring
6. **Content Extraction**: Fetch full page content for top-ranked results
7. **Synthesis**: LLM generates answer with citations
8. **Verification**: Check claims against sources, flag unsupported claims

**Key pattern from Perplexity's architecture:**
- Uses its own search index + third-party APIs
- Real-time query classification to route to appropriate search backend
- Streaming results with progressive refinement
- Citation grounding -- every claim linked to a source

---

## Area 3: Academic / Research Agent Approaches

### STORM (Stanford) -- **Confidence: High** (primary source, GitHub, multiple analyses)

STORM (Synthesis of Topic Outlines through Retrieval and Multi-perspective Question Asking) is the most influential open-source research agent architecture.

**Key ideas:**
1. **Multi-perspective question generation**: Before searching, STORM generates questions from multiple expert perspectives (e.g., a historian, an economist, a journalist might ask different questions about the same topic)
2. **Simulated conversations**: STORM simulates conversations between these "experts" to surface diverse angles
3. **Outline-first generation**: Creates a structured outline before writing, ensuring coherent organization
4. **Citation grounding**: Every claim is linked to retrieved sources

**Co-STORM (2024)**: Extension that adds collaborative discourse -- multiple agents discuss and debate to refine the research

**STORM's influence**: The perspective-based questioning approach has been adopted by multiple subsequent systems. The key insight is that _different framings of the same question retrieve different, complementary information_.

*Source: Stanford OVAL lab, GitHub stanford-oval/storm, Stackademic analysis (Aug 2024).*

### Deep Research Agent Survey Findings

From "Deep Research: A Survey of Autonomous Research Agents" (arxiv 2508.12752), the most comprehensive survey of the field:

**Major architectures and their approaches:**

| System | Approach | Key Innovation |
|--------|----------|---------------|
| **STORM** | Multi-perspective questioning | Diverse expert viewpoints generate better queries |
| **Search-o1** | Adaptive retrieval scheduling | Optimizes when and how often to retrieve |
| **WebPilot** | Distributed sub-agent planning | Specialized agents for different search tasks |
| **DeepResearcher** | End-to-end RL | Learns optimal search policies via reinforcement learning |
| **AutoGLM Rumination** | RL + self-reflection | Plans searches, invokes tools, improves via self-reflection |
| **Kimi-Researcher** | Multi-step reasoning autonomy | Full research pipeline with verification |
| **AgentSquare** | Architecture search | Automatically finds optimal agent pipeline for task |

**Key research findings:**
1. **Iterative retrieval beats single-shot.** Agents that search, evaluate, and search again consistently outperform one-pass retrieval.
2. **Performance improves nearly linearly with test-time compute.** More search iterations = better results, up to diminishing returns.
3. **Self-reflection is critical.** Agents that evaluate their own retrieved information and identify gaps produce significantly better output.
4. **Reinforcement learning improves search policy.** RL-trained agents learn when to search, what to search for, and when to stop.
5. **Structured output matters.** Report-style generation with explicit evidence use outperforms unstructured synthesis.

**Benchmarks in the field:**
- **BrowseComp** (OpenAI): 1,266 complex multi-hop questions
- **DeepSearchQA** (Google): 900 multi-step research tasks across 17 fields
- **DeepResearchGym**: Environment for training research agents
- **WebArena**: Real-world web navigation benchmark
- **MMDeepResearch-Bench** (Jan 2026): Multimodal deep research benchmark, 140 tasks across 21 domains

### Key Patterns from the Literature

**1. Agentic RAG / Corrective RAG (CRAG)**
- Standard RAG: retrieve once, generate
- Agentic RAG: retrieve, evaluate relevance, retrieve more if needed, generate
- CRAG: adds a "corrective" step -- if retrieval is low confidence, trigger web search as fallback
- Self-RAG: model decides at generation time whether to retrieve, and evaluates its own retrieval quality

**2. Adaptive Retrieval**
- Not all queries need the same amount of search
- Simple factual queries: 1 search is enough
- Complex research questions: may need 10+ iterative searches
- Key: let the agent decide when it has "enough" information
- Search-o1: implements "adaptive retrieval scheduling" for this

**3. Chain-of-Search (analogous to Chain-of-Thought)**
- Instead of a single search query, the agent reasons through a sequence of searches
- Each search is informed by what was learned in previous searches
- Generates intermediate "search rationales" explaining why each query was chosen
- The sequence of queries itself becomes a form of reasoning

**4. Plan-Search-Verify Loop**
- Plan: Decompose the question into sub-questions
- Search: Retrieve information for each sub-question
- Verify: Cross-check findings across sources, identify conflicts
- Iterate: If verification fails or gaps exist, plan more searches
- This is the dominant pattern in production deep research systems

---

## Actionable Recommendations for Our Research Agent

Based on all findings, here are concrete changes ranked by expected impact:

### High Impact (Implement First)

**1. Add Query Decomposition Before Search**
- Before running any searches, have the LLM decompose the question into 3-7 focused sub-questions
- Run different sub-questions against different search tools (semantic sub-questions to Exa, specific/factual ones to Brave)
- This is the #1 technique used by every state-of-the-art research system
- Estimated improvement: 30-50% better coverage of the topic

**2. Add Iterative Retrieval (Search-Reflect-Search Loop)**
- After initial search round, have the LLM review results and identify gaps
- Generate follow-up queries for the gaps
- Run 2-3 iterations minimum
- Stop when the LLM judges it has sufficient coverage
- "Performance improves nearly linearly with test-time compute" (from survey paper)
- Estimated improvement: 20-40% better completeness

**3. Add LLM-as-Judge Reranking After Merge**
- After merging results from Exa/Brave/Firecrawl, score each result for relevance
- Simple prompt: "Rate this result 1-5 for relevance to: [query]. Consider authority, recency, and directness."
- Filter out results scoring below 3 before including in synthesis context
- This replaces ad-hoc quality filtering with systematic evaluation
- Estimated improvement: 15-25% better signal-to-noise

### Medium Impact (Implement Second)

**4. Switch to Weighted RRF for Result Merging**
- If currently using simple interleaving or basic RRF, upgrade to weighted RRF
- Weight Exa results higher for exploratory/semantic queries
- Weight Brave results higher for exact-match/factual queries
- Weight Firecrawl results higher when full-page content is needed
- Can adjust weights dynamically based on query type

**5. Add Parallel Search API as a Fourth Source**
- Parallel achieves SOTA on deep research benchmarks (72.6% DeepSearchQA)
- High latency (13.6s) but could be used selectively for complex queries
- Particularly strong for multi-hop reasoning tasks
- Would be the "heavy artillery" option alongside faster Exa/Brave

**6. Add Perplexity Sonar for Quick Answers**
- Use Sonar Fast for simple factual queries where speed matters
- Returns pre-synthesized answers with citations
- Can serve as a "sanity check" against the agent's own synthesis
- Good for: "What is X?", "When did Y happen?", quick lookups

### Lower Impact but Worth Exploring

**7. Multi-Perspective Query Generation (STORM Pattern)**
- Before searching, generate queries from 3+ different expert perspectives
- Example for "AI search methods": a researcher asks about papers, an engineer asks about APIs, a product manager asks about trade-offs
- Surfaces different angles and reduces blind spots

**8. Implement Source Quality Scoring**
- Assign authority scores to domains (academic papers > official docs > blogs > forums)
- Use publication date as a freshness signal
- Weight more authoritative, more recent sources higher in final synthesis
- This is already partially in our system but could be more systematic

**9. Add Verification Step**
- After synthesis, check each claim against the source it cites
- Flag claims that only appear in a single source
- Flag conflicts between sources
- This is what the survey calls "Trustworthy Retrieval-Aligned Citation Evaluation (TRACE)"

**10. Consider Cohere Rerank 3.5 for High-Stakes Research**
- For particularly important research tasks, add a dedicated reranking step
- Cohere Rerank 3.5 at $2/1K searches is cost-effective
- Especially valuable when merging 20+ results from multiple sources
- Can handle multilingual documents natively

---

## Sources

### Primary Sources (High Authority)
1. [AIMultiple: Agentic Search Benchmark 2026](https://aimultiple.com/agentic-search) -- Feb 2026, rigorous benchmark of 8 APIs with bootstrap CI
2. [Deep Research: A Survey of Autonomous Research Agents](https://arxiv.org/html/2508.12752v1) -- arxiv survey paper, comprehensive
3. [Stanford STORM](https://github.com/stanford-oval/storm) -- Primary source, Stanford OVAL lab
4. [Cohere Rerank 3.5 Announcement](https://cohere.com/blog/rerank-3pt5) -- Dec 2024, Cohere official
5. [Elasticsearch: Weighted RRF](https://www.elastic.co/search-labs/blog/weighted-reciprocal-rank-fusion-rrf) -- Sep 2025, Elastic official
6. [OpenSearch: Reciprocal Rank Fusion for Hybrid Search](https://opensearch.org/blog/introducing-reciprocal-rank-fusion-hybrid-search/) -- OpenSearch official
7. [ACM TOIS: An Analysis of Fusion Functions for Hybrid Retrieval](https://dl.acm.org/doi/10.1145/3596512) -- Peer-reviewed academic paper
8. [OpenAI: Introducing Deep Research](https://openai.com/index/introducing-deep-research/) -- OpenAI official blog

### Secondary Sources (Good Authority)
9. [Exa vs Tavily Benchmark](https://exa.ai/versus/tavily) -- Feb 2026, Exa official (potential bias as vendor)
10. [HuMAI: Tavily vs Exa vs Perplexity Comparison](https://www.humai.blog/tavily-vs-exa-vs-perplexity-vs-you-com-the-complete-ai-search-api-comparison-2025/) -- Dec 2025, hands-on practitioner review
11. [Parallel Search API Benchmark](https://parallel.ai/blog/search-api-benchmark) -- Oct 2025, vendor benchmark (potential bias)
12. [Parallel DeepSearchQA Results](https://parallel.ai/blog/deepsearch-qa) -- Dec 2025
13. [Firecrawl: Best Semantic Search APIs](https://www.firecrawl.dev/blog/best-semantic-search-apis) -- Jan 2026
14. [Bright Data: Top Semantic Search APIs](https://brightdata.com/blog/ai/best-semantic-search-apis) -- Feb 2026
15. [Nebius Acquires Tavily for $275M](https://www.bloomberg.com/news/articles/2026-02-10/nebius-agrees-to-buy-ai-agent-search-company-tavily-for-275-million) -- Bloomberg, Feb 2026
16. [Assembled: Better RAG with RRF](https://www.assembled.com/blog/better-rag-results-with-reciprocal-rank-fusion-and-hybrid-search) -- Practitioner blog
17. [Valyu: Benchmarking Search APIs for AI Agents](https://www.valyu.ai/blogs/benchmarking-search-apis-for-ai-agents) -- Oct 2025
18. [Step-DeepResearch Technical Report](https://arxiv.org/html/2512.20491v1) -- arxiv
19. [Towards AI Search Paradigm](https://arxiv.org/html/2506.17188v1) -- arxiv, DAG-based query planning
20. [Jina Reranker v3](https://arxiv.org/abs/2509.25085) -- Sep 2025, late interaction reranking
21. [MMDeepResearch-Bench](https://arxiv.org/html/2601.12346v1) -- Jan 2026, multimodal research agent benchmark

### Community / Practitioner Sources
22. [Data4AI: Brave vs Tavily](https://data4ai.com/blog/vendors-comparison/brave-vs-tavily/) -- Jan 2026
23. [Composio: 9 Top AI Search Engine Tools](https://composio.dev/blog/9-top-ai-search-engine-tools) -- Jan 2026
24. [Linkup vs Perplexity Sonar](https://www.linkup.so/blog/perplexity-sonar-vs-linkup) -- Linkup official (vendor bias)
25. [Chroma Docs: Hybrid Search with RRF](https://docs.trychroma.com/cloud/search-api/hybrid-search) -- Chroma official docs

---

## Open Questions

1. **Parallel Search reliability at scale.** Their benchmarks are impressive but they're newer -- need more independent evaluations and production usage data before making them a core dependency.

2. **Tavily post-acquisition trajectory.** Will Nebius keep Tavily as an independent API, or will it become part of a bundled Nebius offering? This affects whether Tavily remains a viable long-term option.

3. **Optimal number of search iterations.** The survey says "performance improves nearly linearly with compute" but doesn't specify where diminishing returns kick in. Is 3 iterations enough? 5? 10? This needs empirical testing on our specific use cases.

4. **LLM-as-judge vs dedicated reranker cost tradeoff.** Using the LLM for reranking is convenient but uses tokens. At what volume does Cohere Rerank 3.5 become more cost-effective than LLM-based scoring?

5. **Query decomposition quality.** How much does the quality of decomposition affect final results? Does it matter if the LLM generates 3 sub-questions vs 7? Need A/B testing.

6. **Bing API shutdown impact on SERP wrappers.** SerpAPI and Serper may be affected by reduced access to Bing results. Monitor for quality degradation.

7. **How do the benchmarks (AIMultiple, HuMAI, Exa's own) compare methodologically?** There are some discrepancies in rankings across benchmarks, likely due to different query sets and evaluation criteria. The AIMultiple benchmark is the most rigorous (bootstrap CIs, human verification) but limited to AI/LLM domain queries.

---

## Appendix: Quick Reference Decision Matrix

| Query Type | Primary Tool | Secondary Tool | Technique |
|-----------|-------------|---------------|-----------|
| Exploratory research | Exa (semantic) | Brave (keyword) | Query decomposition + RRF merge |
| Exact error/code | Brave (keyword) | Exa (code context) | Direct search, no decomposition needed |
| Company research | Exa (company search) | Brave (site:) | Dedicated endpoint |
| Academic papers | Exa (research_paper category) | Brave (site:arxiv.org) | Date-filtered, citation check |
| Current events | Brave (fast) | Perplexity Sonar | Speed priority, recency filter |
| Complex multi-hop | Parallel (Task API) | Exa + Brave parallel | DAG-based decomposition |
| People lookup | Exa (people search) | Brave (site:linkedin.com) | Dedicated endpoint |
| Full page reading | Firecrawl | Exa (crawling) | Only after identifying URL via search |
| Community sentiment | Exa (tweet category) | Brave | Category filter |
| Code examples | Exa (code context) | Brave (site:github.com) | Dedicated endpoint |
