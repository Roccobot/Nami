# AGENTS.md: le regole di `Roccobot/Nami`

> **Cos'è questo file.** Quello che ogni agente legge all'avvio in questo repo: Codex lo legge
> da sé, Claude Code lo importa da `CLAUDE.md`. Il blocco fra `core:begin` e `core:end` è il
> nucleo universale, copiato da `rules/Core.md` di `Roccobot/tools`; sotto c'è la parte di questo
> repo.

<!-- core:begin (generated from rules/Core.md: edit there, never here) -->
<!-- core:end -->

## 🧭 Il nucleo di `Nami`

- **Che cos'è**: l'app per macOS che mostra immagini e video in una griglia a cascata, fork di
  [FlowVision](https://github.com/netdcy/FlowVision); repo `Roccobot/Nami`, ramo principale `main`.
- **Prima di lavorare**: `memory_context` con `project` = `nami`, poi la nota
  `regole-di-progetto/nami/rules.md` di One AI Memory; `Rules.md` di questo repo ne elenca i
  titoli.
- **La licenza resta GPL-3.0**, con gli avvisi di copyright di FlowVision (`Rules.md` § '⚖️ La
  licenza').
- **FlowVision è il remoto `upstream`, in sola lettura**: le novità si prendono con un merge, e
  prima di usare `gh` si lancia `gh repo set-default Roccobot/Nami` (`Rules.md` § '🌿 Ramo,
  versione e allineamento a FlowVision').
