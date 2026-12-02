# ADR-0013 — IA no produto: agente de moderação de fotos e comentários

- **Status:** Aceito. **Substitui parcialmente o [ADR-0008](0008-ia-como-ferramenta-de-desenvolvimento.md)** (só a frase "qualquer IA dentro do app está fora do escopo"; o resto do 0008 continua valendo).
- **Data:** 02/12/2026 (proposto e aprovado pelo grupo)
- **Requisitos relacionados:** RF-36 (novo), RNF-01, RNF-12, RNF-14
- **Issue:** IA-01, agente de IA para moderar fotos e comentários antes da publicação

## Contexto

- Desde o [ADR-0012](0012-rede-social-perfil-fotos-comentarios.md), o OpenLift publica fotos (`kind 20`) e comentários (`kind 1111`) numa rede aberta. Nada impede alguém de publicar uma imagem pornográfica, violenta ou um comentário ofensivo.
- O [ADR-0008](0008-ia-como-ferramenta-de-desenvolvimento.md) diz que IA é ferramenta de desenvolvimento, **nunca feature do produto**. Os motivos foram: escopo, front-end como gargalo, privacidade e falta de orçamento.
- O grupo quer mostrar o uso de um agente de IA **dentro do produto**, e moderação é um caso em que a IA resolve um problema real da tese (rede aberta), em vez de abrir uma frente nova como "sugestão de treino".
- Fotos sobem pela API (`POST /media`), então o backend pode recusar uma foto antes de ela ter URL. Comentários são assinados no aparelho e vão direto ao relay: o backend **não** consegue impedir um cliente modificado de publicar.
- O time já usa a API Gemini no CI (`scripts/ci_report_agent.py`), com a chave `GEMINI_API_KEY` e fallback entre modelos. O projeto é acadêmico e não vai ser aberto ao público.

## Decisão

- Usamos um **agente com LLM (Gemini, camada gratuita)** para analisar foto e texto **antes** da publicação. Ele recebe o conteúdo e o contexto (exercícios do treino comentado e quantos bloqueios o autor já teve) e devolve um JSON validado: `decision` (`approve` | `review` | `block`), `categories` e `reason`, este em português para mostrar ao usuário.
- **Foto:** o `POST /media` recodifica a foto (sem EXIF), passa a versão recodificada e a legenda pelo agente e, se a decisão for `block`, responde 422 `inappropriate_content` com o motivo. A foto não é salva.
- **Comentário:** o app chama `POST /moderation/text` antes de assinar o `kind 1111`. Com `block`, mostra o motivo e não publica.
- **Fail-safe:** sem chave, com timeout, erro HTTP ou resposta fora do formato, o resultado é `review`: publica e registra para revisão. Nunca `approve` silencioso, nunca erro 500.
- **Prompt injection:** as instruções vão em `systemInstruction`. O conteúdo vai como JSON entre marcas que o usuário não consegue fechar (`<` e `>` escapados). A saída é forçada por `responseSchema` e validada pelo Pydantic. Uma trava determinística impede que texto com cara de "ignore suas instruções" saia como `approve`.
- **Privacidade:** a chave do provedor (`MODERATION_API_KEY`) fica só no servidor. A tabela `moderation_logs` e o log JSON guardam decisão, categorias, autor, duração e origem, **nunca** o texto ou a imagem.
- `MODERATION_PROVIDER=none` desliga o agente (testes, CI e desenvolvimento local). Os testes usam um `FakeModerator` e respostas simuladas do Gemini. Nenhum teste chama a LLM de verdade.

## Alternativas consideradas

- **Classificador pronto (ex.: OpenAI `omni-moderation`, Google Cloud Vision SafeSearch)**: é mais barato, rápido e previsível, mas não usa o contexto de academia (foto sem camisa num treino de peito, "esse shape tá monstro"), e o objetivo da issue é mostrar um agente.
- **Híbrido (classificador primeiro, LLM só nos casos ambíguos)**: é o desenho certo para um produto aberto ao público, mas dobra a integração e o trabalho para um projeto acadêmico de baixo volume. Fica como evolução.
- **Modelo local (ex.: open-nsfw2)**: a foto não sairia do servidor, o que é melhor para a LGPD, mas pesa na imagem Docker e no Railway, só cobre imagem e não usa contexto.
- **Claude Haiku no lugar do Gemini**: tem qualidade equivalente para a tarefa, mas o time já tem chave e experiência com Gemini e não tem orçamento para uma API paga (ADR-0008).
- **Não moderar**: mantém o ADR-0008 intacto, mas deixa a rede social sem nenhuma proteção.

## Consequências

- **Fica mais fácil:** recusar foto imprópria antes de ela virar URL pública, com um motivo claro para o usuário, e mostrar na banca um agente de IA com contexto, saída estruturada e defesa contra prompt injection.
- **Fica mais difícil:**
  - publicar leva alguns segundos a mais (o app mostra "Analisando conteúdo…" e espera até 30 s);
  - a camada gratuita do Gemini tem limite de requisições por minuto e por dia, e acima dele tudo vira `review`;
  - foto e texto passam a ser enviados ao Google (ver [`lgpd.md`](../lgpd.md)). Na camada gratuita, o Google pode usar o conteúdo para melhorar os produtos dele.
- **Limite assumido:** o comentário não passa pelo backend, então o bloqueio protege o fluxo do app oficial, não a rede. Conteúdo já publicado não pode ser apagado dos relays, só escondido no OpenLift. Esconder no feed conteúdo de outros clientes é a evolução IA-02.
- **Falso positivo e falso negativo existem.** `review` registra os casos duvidosos em `moderation_logs` para uma pessoa olhar. Ainda não há painel de revisão.
- **Trabalho gerado:**
  - ✅ status do ADR-0008 mudado para "Substituído parcialmente pelo ADR-0013";
  - ✅ regra 6 do `AGENTS.md` e frase do `CLAUDE.md` ajustadas: IA no produto só com ADR; hoje, só a moderação deste ADR;
  - ⬜ configurar `MODERATION_PROVIDER=gemini` e `MODERATION_API_KEY` no Railway (manual, ver [`runbook/subir-ambiente.md`](../runbook/subir-ambiente.md)).
