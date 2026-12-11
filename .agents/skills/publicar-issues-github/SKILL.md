---
name: publicar-issues-github
description: Publicar no GitHub, com a CLI gh, as issues geradas em docs/backlog/adr-NNNN/. Sempre mostra o que vai criar e espera confirmação; não duplica issues já publicadas.
---

# Skill — publicar issues no GitHub

Use depois de `adr-para-issues`, com as issues já revisadas por uma pessoa.

## Pré-requisitos (verifique, não assuma)

- `gh auth status` autenticado e `gh repo view` apontando para o repositório certo.
- `gh label list`: use só labels que já existem. Se faltar uma, avise; não crie.

## Passos

1. Liste os arquivos de `docs/backlog/adr-NNNN/` em ordem.
2. **Dry run:** mostre a tabela (arquivo | título | labels | depende de | já publicada?). Arquivo com `issue:` preenchido já foi publicado: pule.
3. Peça confirmação explícita ("publicar estas N issues em <repo>?"). Sem confirmação, pare.
4. Para cada issue, em ordem: troque `{{ref:NN}}` pelo `#N` gravado no arquivo NN e rode `gh issue create --title "<title>" --body-file <corpo sem frontmatter> --label "<labels>"`.
5. Grave `issue: #N` e a URL no frontmatter do arquivo.
6. Mostre a tabela final (arquivo | #N | URL).

## Regras

- Nunca crie, edite, feche ou apague issues além das listadas.
- Sem `--assignee` nem milestone, a menos que a pessoa peça.
- Se o `gh` falhar, mostre o erro e ofereça o corpo pronto para colar na web. Não tente contornar.
- Não faça push nem abra PR.

## Saída

Tabela com número e URL de cada issue criada, e as puladas com o motivo.

## Exemplo

[`examples/exemplo-entrada-e-saida.md`](examples/exemplo-entrada-e-saida.md) mostra o dry run e o resultado.
