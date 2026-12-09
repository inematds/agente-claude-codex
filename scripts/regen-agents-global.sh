#!/usr/bin/env bash
# regen-agents-global.sh — regera ~/.codex/AGENTS.md a partir do ~/.claude/CLAUDE.md (fonte única).
# Nei, 09/12/2026: "regera o AGENTS.md" + "um padrão só, venha de onde vier" (Claude, Codex e v3).
# Diferente do adapt-instructions.sh (que é para AGENTS.md de PROJETO e troca CLAUDE.md→AGENTS.md no texto):
#   - mantém o cabeçalho próprio do Codex (tudo antes de "# Regras globais de colaboração" no AGENTS.md atual);
#   - copia o CLAUDE.md inteiro, sem renomear nada (o cabeçalho manda ler o ~/.claude/CLAUDE.md);
#   - tira só as linhas que valem apenas no Claude Code (ver CLAUDE_ONLY).
# Seguro: backup em ~/.codex/AGENTS.md.bak-<data>, grava em arquivo temporário e só troca se o
# drift-instructions.sh sair limpo; senão restaura o anterior e sai 1.
# Uso: regen-agents-global.sh [--dry-run]
set -euo pipefail
SRC="${CLAUDE_MD:-$HOME/.claude/CLAUDE.md}"
DST="${AGENTS_MD:-$HOME/.codex/AGENTS.md}"
DRIFT="$(dirname "$0")/drift-instructions.sh"
CLAUDE_ONLY='AskUserQuestion|hook-longrun|hooks/plugins'
MARCA='^# Regras globais de colaboração'
[ -f "$SRC" ] || { echo "sem $SRC"; exit 1; }
[ -f "$DST" ] || { echo "sem $DST (o cabeçalho do Codex sai dele)"; exit 1; }
DST_REAL="$(readlink -f "$DST")"
grep -qE "$MARCA" "$DST_REAL" || { echo "cabeçalho não achado em $DST_REAL (falta '# Regras globais de colaboração')"; exit 1; }
TMP="$(mktemp "${DST_REAL}.novo.XXXXXX")"; trap 'rm -f "$TMP"' EXIT
{
  sed -n "1,/$MARCA/p" "$DST_REAL" | sed '$d' \
    | sed "s/^> \*\*Regerado em [0-9-]*\*\*/> **Regerado em $(date +%F)**/"
  grep -vE "$CLAUDE_ONLY" "$SRC"
} > "$TMP"
grep -qE "$MARCA" "$TMP" || { echo "geração sem o corpo do CLAUDE.md; nada alterado"; exit 1; }
if [ "${1:-}" = "--dry-run" ]; then diff -u "$DST_REAL" "$TMP" | head -40; echo "(dry-run: nada gravado)"; exit 0; fi
if cmp -s "$TMP" "$DST_REAL"; then touch "$DST_REAL"; echo "[ok] AGENTS.md já igual ao CLAUDE.md"; exit 0; fi
BAK="${DST_REAL}.bak-$(date +%F)"; [ -e "$BAK" ] || cp -a "$DST_REAL" "$BAK"
cp -a "$DST_REAL" "$TMP.ant"; cat "$TMP" > "$DST_REAL"   # cat: mantém dono, modo e os links das contas
if bash "$DRIFT" >/dev/null 2>&1; then rm -f "$TMP.ant"; echo "[ok] AGENTS.md regerado ($(wc -l < "$DST_REAL") linhas; backup $BAK)"; exit 0; fi
cat "$TMP.ant" > "$DST_REAL"; rm -f "$TMP.ant"; echo "[ERRO] drift continuou depois de regerar; AGENTS.md anterior restaurado"; bash "$DRIFT" | head -10; exit 1
