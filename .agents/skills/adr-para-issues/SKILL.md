---
name: adr-para-issues
description: Quebrar um ADR do OpenLift em issues pequenas (uma issue = um PR), com critérios de aceite, arquivos prováveis, skill a usar e dependências. Só planeja; não escreve código nem publica nada.
---

# Skill — ADR para issues

Use quando um ADR (`docs/adr/NNNN-*.md`) já existe e o trabalho que ele gera precisa virar backlog. Esta skill **planeja**: não decide, não implementa e não publica (para publicar, use `publicar-issues-github`).

## Entradas

1. O número do ADR.
2. (Opcional) o recorte: só backend, só frontend, no máximo N issues.

## Passos

1. Leia o ADR inteiro (principalmente **Decisão** e **Consequências**), `AGENTS.md` (regras inegociáveis e convenções), `docs/CONTEXTO.md` §5–7 e os arquivos de código que o ADR toca.
2. Se o ADR deixar decisão em aberto ou contradisser outro ADR aceito, **pare** e liste o que falta. Não escolha.
3. Se o status for `Proposto`, siga em frente, mas escreva no topo da saída: "As issues dependem da aprovação do ADR".
4. Quebre o trabalho em **no máximo 6 issues**. Cada uma: um PR, até 5 arquivos, resolvível em uma sessão curta, com teste.
5. Ordene por dependência. Contrato/schema vem antes da lógica; a lógica, antes da rota.
6. Grave um arquivo por issue em `docs/backlog/adr-NNNN/NN-slug.md`.

## Formato de cada arquivo

- Frontmatter: `title` (Conventional Commits, em português, no imperativo), `labels` (lista), `issue:` (vazio até publicar).
- Corpo: **Contexto** (cita ADR-NNNN e os RF/RN), **Depende de:** `{{ref:NN}}` (ou "nada"), **Pronto quando** (checklist testável), **Arquivos prováveis**, **Skill a usar**, **Fora do escopo**, **Verificação** (comandos exatos).

## Regras

- Português; identificadores em inglês.
- Sem issue "refatorar tudo", sem teste ou sem critério testável.
- Cite só RF/RN que existem em `docs/CONTEXTO.md`.
- Nunca inclua segredo ou dado pessoal.

## Saída

Os arquivos, mais uma tabela (nº | título | depende de | skill) e as decisões em aberto, se houver.

## Exemplo

[`examples/exemplo-entrada-e-saida.md`](examples/exemplo-entrada-e-saida.md) mostra a entrada e uma issue gerada.
