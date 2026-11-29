#!/usr/bin/env python3
"""Convert the validated single-file game into a CSP-safe dashboard chunk."""
from __future__ import annotations
import argparse
from pathlib import Path
import re

ACTIONS = [
    'window.location.reload()',
    'Game.goHome()', 'Game.startCookChapter()', 'Game.startEscapeChapter()',
    'Game.startRushMode()', 'Game.resetCamera()', 'Game.toggleOverdrive()',
    'SoundEngine.toggleBGM()', 'UI.toggleSynthDrawer()', 'Game.beginMainStory()',
    'Game.triggerCookQuickAction()', 'SoundEngine.playStoveIgnite()',
    'SoundEngine.playBubble()', 'SoundEngine.playSauceSqueeze(1.1)',
    'SoundEngine.playSlurp()', 'SoundEngine.playWaterRinse()',
    'SoundEngine.playChime886()', 'SoundEngine.playPotClang()',
    'SoundEngine.playMemeLaugh()', 'Game.bonkRushOctopus()',
    'Game.nextAct()', 'Game.retryCurrent()',
]


def handler_source() -> str:
    lines = ["        const dashboardGameActions = {"]
    for action in ACTIONS:
        lines.append(f"            {action!r}: () => {action},")
    lines.extend([
        "        };",
        "        const desktopGameView = document.getElementById('game-view');",
        "        desktopGameView.addEventListener('click', (event) => {",
        "            const target = event.target instanceof Element ? event.target.closest('[data-game-action]') : null;",
        "            if (!target) return;",
        "            const handler = dashboardGameActions[target.getAttribute('data-game-action')];",
        "            if (!handler) return;",
        "            event.preventDefault();",
        "            handler();",
        "        });",
        "",
    ])
    return '\n'.join(lines)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--dashboard', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    source = args.source.read_text(encoding='utf-8')
    style_match = re.search(r'<style>(.*?)</style>', source, re.S)
    if not style_match:
        raise SystemExit('Game style block not found')
    style = style_match.group(1)
    style = style.replace('html, body {', '#game-view {', 1)
    style = style.replace('body.rush-mode', '#game-view.rush-mode')
    style = style.replace('body.overdrive-mode', '#game-view.overdrive-mode')
    style += """

#game-view[hidden] { display: none !important; }
#game-view {
  position: fixed;
  inset: 0;
  z-index: 1000;
  width: 100%;
  height: 100%;
  overflow: hidden;
}
#exit-game-btn {
  position: fixed;
  right: 14px;
  bottom: 14px;
  z-index: 10000;
  border: 2px solid rgba(51,37,29,.18);
  border-radius: 999px;
  padding: 9px 15px;
  background: rgba(255,250,235,.94);
  color: #33251d;
  font: 800 13px/1.2 -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
  box-shadow: 0 6px 22px rgba(51,37,29,.18);
  cursor: pointer;
}
#exit-game-btn:hover { background: #fcd34d; }
"""
    body = source.split('<body>', 1)[1].split('<script>', 1)[0]
    body, action_count = re.subn(
        r'onclick="([^"]+)"',
        lambda match: f'data-game-action="{match.group(1)}"',
        body,
    )
    if action_count != 26:
        raise SystemExit(f'Expected 26 inline actions, found {action_count}')
    if 'onclick=' in body:
        raise SystemExit('Inline action remains')
    script = source.split('<script>', 1)[1].split('</script>', 1)[0]
    marker = '        window.Game = Game;'
    if marker not in script:
        raise SystemExit('Game export marker not found')
    script = script.replace(marker, marker + '\n\n' + handler_source(), 1)
    script = script.replace(
        "document.body.classList.toggle('rush-mode', active);",
        "document.body.classList.toggle('rush-mode', active);\n                document.getElementById('game-view').classList.toggle('rush-mode', active);",
    )
    script = script.replace(
        "document.body.classList.add('overdrive-mode');",
        "document.body.classList.add('overdrive-mode');\n                    document.getElementById('game-view').classList.add('overdrive-mode');",
    )
    script = script.replace(
        "document.body.classList.remove('overdrive-mode');",
        "document.body.classList.remove('overdrive-mode');\n                    document.getElementById('game-view').classList.remove('overdrive-mode');",
    )
    runtime = (
        "import './game.css';\n"
        "import * as THREE_NAMESPACE from './vendor/three.min.js';\n"
        "window.THREE = THREE_NAMESPACE;\n\n"
        + script + '\n'
    )
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / 'game-runtime.js').write_text(runtime, encoding='utf-8')
    (args.output / 'game.css').write_text(style, encoding='utf-8')
    dashboard = args.dashboard.read_text(encoding='utf-8')
    game_view = (
        '\n  <div id="game-view" hidden>\n'
        '    <button id="exit-game-btn" type="button" aria-label="退出游戏并返回小屋">← 返回小屋</button>\n'
        + body +
        '\n  </div>\n'
    )
    if 'id="game-view"' in dashboard:
        dashboard, replacements = re.subn(
            r'\n  <div id="game-view" hidden>[\s\S]*\n  </div>\n</body>',
            lambda _: game_view + '</body>',
            dashboard,
            count=1,
        )
        if replacements != 1:
            raise SystemExit('Could not replace the existing game view')
    else:
        dashboard = dashboard.replace('</body>', game_view + '</body>', 1)
    args.dashboard.write_text(dashboard, encoding='utf-8')
    print(f'Generated CSP-safe runtime, CSS and game view with {action_count} delegated actions.')


if __name__ == '__main__':
    main()
