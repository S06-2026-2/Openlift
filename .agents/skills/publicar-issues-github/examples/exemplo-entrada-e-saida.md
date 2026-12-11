# Exemplo — publicar issues

## Entrada

> Use a skill `publicar-issues-github` em `docs/backlog/adr-0014/`.

## Dry run (antes de criar)

| Arquivo | Título | Labels | Depende de | Já publicada? |
|---|---|---|---|---|
| 01-schemas.md | feat(api): adicionar schemas de recordes pessoais | backend | nada | não |
| 02-servico-recordes.md | feat(api): calcular recordes pessoais no stats_service | backend | 01 | não |
| 03-rota-recordes.md | feat(api): expor GET /stats/records | backend | 01, 02 | não |

Pergunta: "Publicar estas 3 issues em <dono>/<repo>?" — a skill espera a resposta.

## Resultado (depois da confirmação)

| Arquivo | Issue | URL |
|---|---|---|
| 01-schemas.md | #61 | https://github.com/<dono>/<repo>/issues/61 |
| 02-servico-recordes.md | #62 | https://github.com/<dono>/<repo>/issues/62 |
| 03-rota-recordes.md | #63 | https://github.com/<dono>/<repo>/issues/63 |

Rodar de novo não cria nada: os três arquivos já têm `issue:` preenchido e são pulados.
