#!/usr/bin/env bash
# drift-execucao.sh — o drift-instructions.sh confere o TEXTO das regras (CLAUDE.md → AGENTS.md). Este confere o que
# EXECUTA as regras nos três (Claude, Codex, bot v3): skills, ganchos, trava do git, regra de avisos e o prompt do v3.
# Nasceu da auditoria de 09/12/2026: 7 guias do Codex fora do padrão com o texto das regras em dia (o template antigo,
# sessão longa sem reler a skill, nenhuma trava no push, Codex sem PreToolUse). Só lê. Sai 1 se faltar algo.
# Uso: drift-execucao.sh [--home DIR]   (DIR = home a conferir; padrão $HOME, útil para teste com cópia)
set -u
H="$HOME"; [ "${1:-}" = "--home" ] && H="$2"
P="$H/projetos"
falta=0; aviso=0
ok()   { echo "[ok] $*"; }
mal()  { echo "[falta] $*"; falta=$((falta+1)); }
avisa(){ echo "[aviso] $*"; aviso=$((aviso+1)); }

corpo() { awk 'BEGIN{f=0} NR==1&&/^---/{f=1;next} f&&/^---/{f=0;next} !f' "$1"; }  # SKILL.md sem o cabeçalho (o Codex usa outro formato)

# 1) Skills do padrão: as que roteiam projeto/guia/portal/Telegram existem nos dois e apontam para a MESMA pasta
for s in projetos-landing-guia atualiza-portal playbook-implementacao postar-telegram session-handoff; do
  a=$(readlink -f "$H/.claude/skills/$s" 2>/dev/null); b=$(readlink -f "$H/.agents/skills/$s" 2>/dev/null)
  if [ -z "$a" ] || [ ! -e "$a/SKILL.md" ]; then mal "skill $s ausente no Claude"
  elif [ -z "$b" ] || [ ! -e "$b/SKILL.md" ]; then mal "skill $s ausente no Codex (~/.agents/skills)"
  elif [ "$a" != "$b" ] && ! cmp -s <(corpo "$a/SKILL.md") <(corpo "$b/SKILL.md"); then mal "skill $s diverge (corpo): Claude=$a Codex=$b"
  else ok "skill $s igual nos dois"; fi
done
n=0; for d in "$H"/.claude/skills/*/; do s=$(basename "$d"); [ -e "$d/SKILL.md" ] || continue; [ -e "$H/.agents/skills/$s" ] || n=$((n+1)); done
[ "$n" = 0 ] && ok "todas as skills do Claude estão no Codex" || avisa "$n skill(s) do Claude sem link no Codex (scripts/sync-skills.sh)"

# 2) Modelo do guia: o template antigo não pode voltar para a pasta da skill
L=$(readlink -f "$H/.claude/skills/projetos-landing-guia")
[ -e "$L/assets/template.html" ] && mal "template.html antigo voltou para $L/assets (o modelo é confere-link/guia)" || ok "sem template antigo na skill de guia"
[ -f "$P/confere-link/guia/index.html" ] && ok "modelo vigente confere-link/guia presente" || mal "modelo vigente $P/confere-link/guia ausente"

# 3) Ganchos: a mesma trava de comando nos dois
grep -q "agente-que-aprende/gancho.py" "$H/.claude/settings.json" 2>/dev/null && ok "Claude: PreToolUse com o gancho de lições" || mal "Claude sem o gancho PreToolUse (agente-que-aprende/gancho.py)"
CH=$(sed -n 's/^CODEX_HOME=//p' "$H/.config/inema/codex-conta.env" 2>/dev/null); CH=${CH:-$H/.codex}
if grep -q "gancho-codex.py" "$CH/hooks.json" 2>/dev/null; then
  ok "Codex: PreToolUse com o gancho de lições ($CH/hooks.json)"
  if grep -q "hooks.json:pre_tool_use:0:0\"\]" "$CH/config.toml" 2>/dev/null \
     && grep -A2 "$CH/hooks.json:pre_tool_use:0:0" "$CH/config.toml" | grep -q trusted_hash; then
    ok "Codex: gancho PreToolUse confiado em $CH"
  else
    mal "Codex: gancho PreToolUse ainda NÃO confiado em $CH (abra o codex no terminal e aprove o hook novo em /hooks)"
  fi
else
  mal "Codex sem o gancho PreToolUse ($CH/hooks.json)"
fi

# 4) Trava do git (vale para qualquer agente, timer ou bot que der push)
hp=$(HOME="$H" git config --global --get core.hooksPath 2>/dev/null)
[ "$(readlink -f "${hp:-/nada}")" = "$(readlink -f "$P/wifi/git-hooks")" ] && ok "git: pre-push global da régua do guia ligado" || mal "git: core.hooksPath global não aponta para $P/wifi/git-hooks"
[ -x "$P/wifi/git-hooks/pre-push" ] && ok "git: pre-push presente" || mal "git: $P/wifi/git-hooks/pre-push ausente"

# 5) Regra de avisos de fim (terminal): um arquivo só para Claude e Codex; o v3 aponta o mesmo
R="$P/execucao-longa/regras/avisos-terminal.md"
[ "$(readlink -f "$H/.codex/hooks/avisos-terminal.md")" = "$(readlink -f "$R")" ] && ok "Codex lê a mesma regra de avisos do Claude" || mal "Codex não lê $R"
grep -q "Pendências" "$R" 2>/dev/null && ok "regra de avisos com pendências do pedido inteiro" || mal "regra de avisos sem a lista de pendências"

# 6) Bot v3: o prompt aponta as mesmas peças
V="$P/openpcbotv3/src/orquestrador/skills.ts"
for t in ".claude/CLAUDE.md" "confere-link/guia" "pronto-para-revisar.py" "avisos-terminal.md"; do
  grep -q "$t" "$V" 2>/dev/null && ok "v3 aponta $t" || mal "v3 (skills.ts) não aponta $t"
done
if [ -f "$P/openpcbotv3/dist/orquestrador/skills.js" ] && ! grep -q "avisos-terminal.md" "$P/openpcbotv3/dist/orquestrador/skills.js"; then
  avisa "v3: código-fonte atualizado, mas o build no ar (dist/) ainda é o antigo (bash scripts/instalar-servico.sh)"
fi

# 6b) O v3 se identifica na trava do git (PADRAO_AGENTE), para a auditoria saber quem deu push (10/12/2026)
A="$P/openpcbotv3/dist/fila/ambiente-assinatura.js"
if [ -f "$A" ]; then
  grep -q "PADRAO_AGENTE" "$A" && ok "v3 se identifica na trava (PADRAO_AGENTE)" || mal "v3 no ar não se identifica na trava (falta PADRAO_AGENTE em src/fila/ambiente-assinatura.ts + instalar-servico.sh)"
fi

# 7) Texto das regras (drift-instructions.sh)
if [ "$H" = "$HOME" ]; then
  bash "$(dirname "$0")/drift-instructions.sh" >/dev/null 2>&1 && ok "texto das regras (CLAUDE.md → AGENTS.md) em dia" || mal "texto das regras com drift (scripts/drift-instructions.sh)"
fi

echo "---"
echo "$falta falta(s), $aviso aviso(s)"
[ "$falta" = 0 ]
