#!/usr/bin/env bash
set -euo pipefail

# deep-researcher installer
# Installs the hybrid research agent + live status bar overlay for Claude Code

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
CLAUDE_DIR="$HOME/.claude"
AGENTS_DIR="$CLAUDE_DIR/agents"
SETTINGS_FILE="$CLAUDE_DIR/settings.json"
PYTHON="$(command -v python3 || echo "/usr/bin/python3")"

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

# Step 2: Install status bar overlay
echo -e "${BOLD}Step 2: Installing status bar overlay...${RESET}"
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

# Step 3: Update Claude Code settings
echo -e "${BOLD}Step 3: Configuring statusline...${RESET}"

OVERLAY_PATH="$REPO_DIR/research_overlay.py"

if [ -f "$SETTINGS_FILE" ]; then
    # Check if statusLine already exists
    if grep -q '"statusLine"' "$SETTINGS_FILE"; then
        # Backup current settings
        cp "$SETTINGS_FILE" "$SETTINGS_FILE.backup"
        echo -e "  ${DIM}  Backed up settings to $SETTINGS_FILE.backup${RESET}"

        # Update the statusLine command using python for safe JSON manipulation
        $PYTHON -c "
import json, sys
with open('$SETTINGS_FILE', 'r') as f:
    settings = json.load(f)
settings['statusLine'] = {
    'type': 'command',
    'command': '$PYTHON \"$OVERLAY_PATH\"'
}
with open('$SETTINGS_FILE', 'w') as f:
    json.dump(settings, f, indent=2)
    f.write('\n')
"
        echo -e "  ${GREEN}✓${RESET} Updated statusLine in $SETTINGS_FILE"
    else
        # Add statusLine to existing settings
        $PYTHON -c "
import json
with open('$SETTINGS_FILE', 'r') as f:
    settings = json.load(f)
settings['statusLine'] = {
    'type': 'command',
    'command': '$PYTHON \"$OVERLAY_PATH\"'
}
with open('$SETTINGS_FILE', 'w') as f:
    json.dump(settings, f, indent=2)
    f.write('\n')
"
        echo -e "  ${GREEN}✓${RESET} Added statusLine to $SETTINGS_FILE"
    fi
else
    # Create settings file
    mkdir -p "$CLAUDE_DIR"
    cat > "$SETTINGS_FILE" << SETTINGS
{
  "statusLine": {
    "type": "command",
    "command": "$PYTHON \"$OVERLAY_PATH\""
  }
}
SETTINGS
    echo -e "  ${GREEN}✓${RESET} Created $SETTINGS_FILE"
fi

# Step 4: Check MCP servers
echo ""
echo -e "${BOLD}Step 4: Checking MCP server requirements...${RESET}"
echo -e "  ${DIM}The researcher agent requires these MCP servers:${RESET}"

MCP_MISSING=0
for SERVER in "brave-search" "firecrawl" "exa"; do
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
echo -e "  ${CYAN}2.${RESET} Status bar overlay → wired into Claude Code statusline"
echo ""
echo -e "  ${BOLD}Try it out:${RESET}"
echo -e "  ${DIM}  Open Claude Code and ask:${RESET}"
echo -e "  ${CYAN}  \"Compare Postgres vs MongoDB for a real-time analytics dashboard\"${RESET}"
echo ""
echo -e "  ${BOLD}To uninstall:${RESET}"
echo -e "  ${DIM}  bash $(basename "$0") --uninstall${RESET}"
echo ""
