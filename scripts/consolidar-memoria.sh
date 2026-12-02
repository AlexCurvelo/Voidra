#!/usr/bin/env bash
# Saúde da memória do projeto demo. Não altera nenhum arquivo.
# Uso:
#   scripts/consolidar-memoria.sh             # relatório completo no terminal
#   scripts/consolidar-memoria.sh --relatorio # idem
#   scripts/consolidar-memoria.sh --timer     # silencioso; grava relatório só se houver alerta
set -euo pipefail

ROOT="/home/korwoo/projetos/demo"
MODO="${1:---relatorio}"
LIM_AGENTS=100
LIM_MEM=200

AGENTS="$ROOT/AGENTS.md"
MEM="$ROOT/MEMORIA-PROJETO.md"
DIR_MEM="$ROOT/memoria"

linhas() { if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi; }
bytes()  { if [ -f "$1" ]; then wc -c < "$1" | tr -d ' '; else echo 0; fi; }

L_A=$(linhas "$AGENTS"); B_A=$(bytes "$AGENTS")
L_M=$(linhas "$MEM");    B_M=$(bytes "$MEM")

alertas=()
[ "$L_A" -gt "$LIM_AGENTS" ] && alertas+=("AGENTS.md com $L_A linhas (limite $LIM_AGENTS)")
[ "$L_M" -gt "$LIM_MEM" ] && alertas+=("MEMORIA-PROJETO.md com $L_M linhas (limite $LIM_MEM)")

dups=$(grep -E '^##+ ' "$MEM" 2>/dev/null | sort | uniq -d || true)
[ -n "$dups" ] && alertas+=("Títulos duplicados: $(echo "$dups" | tr '\n' ' ')")

relatorio() {
  echo "# Relatório de memória — $(date '+%Y-%m-%d %H:%M')"
  echo
  echo "| Arquivo | Linhas | Bytes | Limite |"
  echo "|---|---|---|---|"
  echo "| AGENTS.md | $L_A | $B_A | $LIM_AGENTS |"
  echo "| MEMORIA-PROJETO.md | $L_M | $B_M | $LIM_MEM |"
  echo
  echo "## Diários"
  local achou=0
  while IFS= read -r f; do
    achou=1
    printf -- "- %s (%s linhas)\n" "$(basename "$f")" "$(linhas "$f")"
  done < <(find "$DIR_MEM" -maxdepth 1 -type f -name '20??-??-??.md' 2>/dev/null | sort)
  [ "$achou" -eq 0 ] && echo "- (nenhum)"
  echo
  if [ ${#alertas[@]} -eq 0 ]; then
    echo "Status: OK — nada a consolidar."
  else
    echo "Status: AÇÃO NECESSÁRIA"
    for a in "${alertas[@]}"; do echo "- $a"; done
    echo
    echo "Rode: /memoria consolidar"
  fi
}

if [ "$MODO" = "--timer" ]; then
  if [ ${#alertas[@]} -gt 0 ]; then
    mkdir -p "$DIR_MEM/relatorios"
    relatorio > "$DIR_MEM/relatorios/$(date +%Y-%m-%d).txt"
  fi
else
  relatorio
fi
