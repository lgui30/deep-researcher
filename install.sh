#!/usr/bin/env bash
set -euo pipefail

# deep-researcher installer
# Installs the hybrid research agent + live status bar overlay for Claude Code

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
CLAUDE_DIR="$HOME/.claude"
AGENTS_DIR="$CLAUDE_DIR/agents"
SETTINGS_FILE="$CLAUDE_DIR/settings.json"
PYTHON="$(command -v python3 || echo "/usr/bin/python3")"

# Known-good MCP server versions (for reference — these are installed by the user, not this script)
# @anthropic-ai/brave-search-mcp@1.x
# exa-mcp-server@1.x
# firecrawl-mcp@1.x

# Colors
GREEN='\033[32m'
YELLOW='\033[33m'
CYAN='\033[36m'
RED='\033[31m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

echo ""
echo -e "${CYAN}${BOLD}deep-researcher${RESET} — hybrid search agent for Claude Code"
echo -e "${DIM}Combines semantic (Exa) + keyword (Brave+Firecrawl) search with live status bar${RESET}"
echo ""

# Check prerequisites
echo -e "${BOLD}Checking prerequisites...${RESET}"

if ! command -v claude &>/dev/null; then
    echo -e "${RED}Error: Claude Code CLI not found.${RESET}"
    echo "Install it from: https://docs.anthropic.com/en/docs/claude-code"
    exit 1
fi

if ! $PYTHON --version &>/dev/null; then
    echo -e "${RED}Error: Python 3 not found.${RESET}"
    exit 1
fi

echo -e "  ${GREEN}✓${RESET} Claude Code found"
echo -e "  ${GREEN}✓${RESET} Python 3 found ($($PYTHON --version))"
echo ""

# Step 1: Install researcher agent
echo -e "${BOLD}Step 1: Installing researcher agent...${RESET}"
mkdir -p "$AGENTS_DIR"
cp "$REPO_DIR/researcher.md" "$AGENTS_DIR/researcher.md"
echo -e "  ${GREEN}✓${RESET} Copied to $AGENTS_DIR/researcher.md"

# Step 2: Install progress tracking hook
echo -e "${BOLD}Step 2: Installing progress tracking hook...${RESET}"
HOOKS_DIR="$CLAUDE_DIR/hooks"
mkdir -p "$HOOKS_DIR"
cp "$REPO_DIR/research_progress_hook.py" "$HOOKS_DIR/research_progress_hook.py"
echo -e "  ${GREEN}✓${RESET} Copied to $HOOKS_DIR/research_progress_hook.py"

# Step 2b: Install status bar overlay
echo -e "${BOLD}Step 2b: Installing status bar overlay...${RESET}"
cp "$REPO_DIR/research_overlay.py" "$REPO_DIR/research_overlay_installed.py"

# Check if user has claude-pulse installed
PULSE_SCRIPT=""
if [ -f "$HOME/project/claude-pulse/claude_status.py" ]; then
    PULSE_SCRIPT="$HOME/project/claude-pulse/claude_status.py"
elif [ -f "$HOME/.claude-pulse/claude_status.py" ]; then
    PULSE_SCRIPT="$HOME/.claude-pulse/claude_status.py"
fi

if [ -n "$PULSE_SCRIPT" ]; then
    echo -e "  ${GREEN}✓${RESET} Found claude-pulse at $PULSE_SCRIPT"
    echo -e "  ${DIM}  Status bar will show research progress + pulse metrics${RESET}"
else
    echo -e "  ${YELLOW}!${RESET} claude-pulse not found — status bar will show research progress only"
    echo -e "  ${DIM}  Install claude-pulse for full metrics: https://github.com/NoobyGains/claude-pulse${RESET}"
fi

# Step 3: Update Claude Code settings (statusline + SubagentStart hook)
echo -e "${BOLD}Step 3: Configuring statusline + hooks...${RESET}"

OVERLAY_PATH="$REPO_DIR/research_overlay.py"
HOOK_CMD="python3 \\\"\\$HOME/.claude/hooks/research_progress_hook.py\\\""

# Backup existing settings
if [ -f "$SETTINGS_FILE" ]; then
    cp "$SETTINGS_FILE" "$SETTINGS_FILE.backup"
    echo -e "  ${DIM}  Backed up settings to $SETTINGS_FILE.backup${RESET}"
fi

# Use Python for safe JSON manipulation of all settings
$PYTHON -c "
import json, os

settings_file = '$SETTINGS_FILE'
overlay_path = '$OVERLAY_PATH'
python_path = '$PYTHON'

# Load existing settings or create new
if os.path.exists(settings_file):
    with open(settings_file, 'r') as f:
        settings = json.load(f)
else:
    os.makedirs(os.path.dirname(settings_file), exist_ok=True)
    settings = {}

# Set statusLine
settings['statusLine'] = {
    'type': 'command',
    'command': f'{python_path} \"{overlay_path}\"'
}

# Add SubagentStart hook for researcher progress tracking
hooks = settings.setdefault('hooks', {})
subagent_hooks = hooks.setdefault('SubagentStart', [])

# Check if researcher hook already exists
has_researcher_hook = any(
    h.get('matcher') == 'researcher' and
    any('research_progress_hook' in hook.get('command', '')
        for hook in h.get('hooks', []))
    for h in subagent_hooks
)

if not has_researcher_hook:
    subagent_hooks.append({
        'matcher': 'researcher',
        'hooks': [{
            'type': 'command',
            'command': 'python3 \"\$HOME/.claude/hooks/research_progress_hook.py\"'
        }]
    })

with open(settings_file, 'w') as f:
    json.dump(settings, f, indent=2)
    f.write('\n')
"

echo -e "  ${GREEN}✓${RESET} Configured statusLine overlay"
echo -e "  ${GREEN}✓${RESET} Added SubagentStart hook for progress tracking"

# Step 4: Check MCP servers
echo ""
echo -e "${BOLD}Step 4: Checking MCP server requirements...${RESET}"
echo -e "  ${DIM}The researcher agent requires these MCP servers:${RESET}"

MCP_MISSING=0
for SERVER in "brave-search" "firecrawl" "exa" "tavily"; do
    if grep -q "\"$SERVER\"" "$CLAUDE_DIR"/settings*.json 2>/dev/null || \
       grep -q "\"$SERVER\"" "$HOME"/.claude.json 2>/dev/null; then
        echo -e "  ${GREEN}✓${RESET} $SERVER"
    else
        echo -e "  ${YELLOW}!${RESET} $SERVER — ${DIM}not detected (may be configured elsewhere)${RESET}"
        MCP_MISSING=$((MCP_MISSING + 1))
    fi
done

if [ $MCP_MISSING -gt 0 ]; then
    echo ""
    echo -e "  ${YELLOW}Note:${RESET} Configure missing MCP servers in your Claude Code settings."
    echo -e "  ${DIM}  See: https://docs.anthropic.com/en/docs/claude-code/mcp${RESET}"
fi

# Done
echo ""
echo -e "${GREEN}${BOLD}Installation complete!${RESET}"
echo ""
echo -e "  ${BOLD}What's installed:${RESET}"
echo -e "  ${CYAN}1.${RESET} Researcher agent → $AGENTS_DIR/researcher.md"
echo -e "  ${CYAN}2.${RESET} Progress hook → $HOOKS_DIR/research_progress_hook.py"
echo -e "  ${CYAN}3.${RESET} Status bar overlay → wired into Claude Code statusline"
echo ""
echo -e "  ${BOLD}Try it out:${RESET}"
echo -e "  ${DIM}  Open Claude Code and ask:${RESET}"
echo -e "  ${CYAN}  \"Compare Postgres vs MongoDB for a real-time analytics dashboard\"${RESET}"
echo ""
echo -e "  ${BOLD}To uninstall:${RESET}"
echo -e "  ${DIM}  bash $(basename "$0") --uninstall${RESET}"
echo ""
