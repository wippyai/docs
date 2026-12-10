---
title: "Sessões"
description: "Detalhes de ferramentas, raciocínio, verificação do leitor e compatibilidade no Release 1 e no Release 2."
---

# Sessões

## Detalhes de chamadas de ferramentas

Release 1 inclui detalhes de chamadas no Session 0.8.0 com Web Host 1.0.74. Com a aprovação ativa, use Agent 0.5.17. Release 2 adiciona raciocínio do provedor e verificação do leitor no Session 0.9.0, Web Host 1.0.75 (pacotes npm 0.0.75, incluindo `@wippy-fe/thinking`), `wippy/llm` 0.5.31 e `wippy/agent` 0.5.18.

Defina os requisitos na dependência `wippy/session`. O Host lê as configurações de `GET /api/v1/sessions/capabilities`. Não há uma configuração separada na facade.

| Requisito | Variável de ambiente | Padrão | Valores |
|---|---|---|---|
| `session_show_tool_details` | Nenhuma | `none` | `none`, `summary`, `full` |
| `session_show_thinking` | Nenhuma | `none` | `none`, `summary`, `full` |
| `session_thinking_stream` | Nenhuma | `live` | `live`, `after_step` |
| `details_viewer_check` | Nenhuma | `false` | `true`, `false` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

Em `session_show_tool_details`, o booleano `true` e a string `"true"` são lidos como `full`. `false` e `"false"` são lidos como `none`. Um valor ausente usa `none` sem aviso. Valores vazios ou inválidos usam `none` e registram um aviso durante a leitura. Os valores diferenciam maiúsculas de minúsculas e não removem espaços. Em `tool_approval_enforcement`, qualquer valor diferente de `off` é lido como `enforce`.

As configurações de visibilidade, fluxo de raciocínio e verificação do leitor são parâmetros do registro. Elas não têm variáveis de ambiente. Defina-as em `parameters:` na dependência Session ou com `-o wippy.session:<name>:default=<value>`.

`session_show_thinking` usa as mesmas regras de leitura que `session_show_tool_details`. Em `none`, os clientes não recebem conteúdo de raciocínio. Em `summary`, recebem um rótulo e duração. Em `full`, podem receber texto legível do provedor. Os limites do agente e da sessão podem reduzir o nível.

Sem `session_thinking_stream`, o valor é `live`. Valores vazios ou inválidos, incluindo booleanos, usam `after_step` e registram um WARN na leitura. `after_step` envia apenas marcadores durante a etapa e entrega texto mascarado pelo histórico.

Sem `details_viewer_check`, o valor é `false`. O booleano `true` ou a string `"true"` ativa a verificação. `false` ou `"false"` a desativa. Qualquer outro valor definido, incluindo uma string vazia, ativa a verificação e registra um WARN na leitura. O null de YAML equivale a ausência; a string CLI `"null"` é inválida. Todas as strings diferenciam maiúsculas de minúsculas e não removem espaços.

```yaml
- name: dep.wippy.session
  kind: ns.dependency
  component: wippy/session
  parameters:
    - name: session_show_tool_details
      value: full
```

A configuração do aplicativo limita `arguments`, `result`, `error` e `timing`. O trait `wippy.session.traits:call_details`, `meta.display` da ferramenta e `config.call_details` da sessão podem reduzir cada nível. O menor nível se aplica. As leituras aplicam os limites salvos e atuais e combinam as duas listas de máscaras. Aumentar um limite ou remover uma marca sensível não revela conteúdo antigo. Uma linha sem marca de visibilidade válida não expõe detalhes.

| Nível | Conteúdo visível |
|---|---|
| `none` | Nenhum detalhe. O status das chamadas públicas continua visível. |
| `summary` | Uma linha criada com argumentos ou resultados mascarados. Erros mostram `The tool failed`. A duração da execução pode ser exibida. |
| `full` | Valores completos mascarados e uma prévia limitada. A duração da execução pode ser exibida. |

A duração da execução não inclui a espera pela aprovação.

Um cartão nativo de aprovação pendente sempre mostra uma prévia mascarada dos argumentos, mesmo em `none`. Após a decisão, os limites normais se aplicam. O armazenamento e o contexto do modelo mantêm os valores originais completos. Os limites de exibição afetam apenas os dados recebidos por usuários e clientes. O modelo ainda pode repetir um valor oculto na resposta. Consulte [as configurações para autores de ferramentas](./agents.md#tool-detail-display).

### Clientes do histórico REST

Verifique `call_details: 1` nas capacidades. As linhas de função e delegação têm `details.arguments`, `details.result`, `details.error` e `details.timing`. Cada descritor tem a seguinte forma:

```ts
type ToolDetail = {
  level: "none" | "summary" | "full"
  availability: "available" | "restricted" | "not_captured" | "pending"
  summary: string | null
  preview: { value: unknown, cut: string[], numbers: string[] } | null
  has_full: boolean
  masked_paths: string[]
}
```

`availability` é `available`, `restricted`, `not_captured` ou `pending`. Em `none`, `summary` e `preview` são null, `has_full` é false e `masked_paths` está vazio. Um null JSON capturado pode ser `available` e difere de um valor ausente. `preview.value` tem limite de 8192 bytes UTF-8 e profundidade de contêineres 6. `cut` lista os caminhos reduzidos. `numbers` lista números representados como strings exatas.

Atualize clientes que leem valores brutos de chamadas em `data` ou `metadata.result`, incluindo telas administrativas de histórico. Use `details` para decidir o que exibir. Os campos permanecem por compatibilidade, mas não retornam mais valores brutos sem restrições. Em `full`, `data` contém texto JSON mascarado dos argumentos e `metadata.result` contém o resultado ou falha JSON nativo mascarado. Abaixo do nível correspondente, são null. Os valores completos não são cortados ao tamanho da prévia. O `data` da resposta do assistente não muda.

Respostas do histórico e linhas projetadas incluem `details_revision`. `latest_message` usa o mesmo filtro. Chamadas privadas não têm linha nem evento para clientes. Para chamadas não executadas por motivo de aprovação, o cliente redige a nota com base no estado da aprovação. A instrução salva para o modelo não é enviada como texto de erro.

### Raciocínio do provedor

Os clientes exibem uma caixa de raciocínio por etapa do modelo, em ordem com as linhas de ferramentas. Os fragmentos contêm `type: "thinking"`, `session_id`, `response_id` e `details_revision`. `response_id` identifica a etapa, não a mensagem do usuário nem a chamada. Use o `response_id` no nível superior da linha do histórico para associá-la à caixa ao vivo.

Session cria os marcadores `state: "started"` e `state: "finished"`. Deltas de texto usam `content` e podem incluir `kind`. O término contém `duration_ms` e `outcome` (`completed`, `stopped` ou `error`). Marcadores não contêm texto. Vários blocos do provedor usam um único par de marcadores. Uma etapa sem evidência de raciocínio não tem marcadores. A configuração de aplicação `none` suprime todos os fragmentos de raciocínio.

As linhas REST do assistente expõem `details.thinking` com os campos do descritor de ferramenta. Apenas `full` e `available` adicionam o texto completo mascarado em `details.thinking.text`. `summary` retorna apenas rótulo e duração. `none` não retorna conteúdo. Omissão conhecida do provedor usa `provider_withheld`; falta de captura usa `not_captured`. Raciocínio tem `masked_paths: []` e não usa `pending` no histórico. O `data` do assistente continua sendo a resposta. REST nunca expõe `metadata.thinking` interno nem blocos de reprodução do provedor.

`metadata.reasoning` contém apenas `duration_ms` e `kind`. Os tipos são `summary`, `text`, `progress`, `withheld` e `none`. Duração não medida é null. A duração mede o intervalo observado, não CPU do provedor nem tempo faturado. Os dados de raciocínio sem conteúdo podem permanecer em qualquer nível.

As capacidades mantêm `call_details: 1` e adicionam `session_show_thinking`, o `session_thinking_stream` configurado, `thinking_stream` e `details_viewer_check`. `thinking_stream` só é true com raciocínio da aplicação `full`, modo `live` e verificação desativada. Texto ao vivo também exige nível efetivo `full` na etapa. A ausência da capacidade de raciocínio significa desativado. A leitura da sessão expõe o limite em `session.details.thinking`; descritores de linha podem ser inferiores. Histórico, linhas, leituras da sessão e fragmentos têm `details_revision`. Uma revisão nova invalida conteúdo carregado ou aguardando envio.

Com `after_step`, Session une os fragmentos antes de mascarar. Cópias exatas de strings sensíveis de argumentos ou resultados de ferramentas de toda a sessão viram `[hidden: sensitive]`, incluindo turnos anteriores e ferramentas privadas. Aplicam-se marcas salvas e atuais, incluindo `writeOnly` do esquema de entrada. Objetos e arrays marcados fornecem suas strings descendentes. Apenas strings com pelo menos quatro pontos de código Unicode entram na máscara de texto. A comparação diferencia maiúsculas de minúsculas e não normaliza. Ocorrências sobrepostas ou contíguas formam um único trecho oculto. Mais de 10 000 ocorrências ocultam todo o texto.

REST mascara a captura completa nos dois modos. O texto ao vivo em `live` não é mascarado. Um valor dividido entre fragmentos de transporte é mascarado após a união. Um valor que o modelo reescreve, divide no texto gerado ou parafraseia não é mascarado. Não há detector automático de segredos.

Uma etapa apenas com raciocínio e sem resposta, chamadas, rodada de comportamento ou apresentação final de artefato não cria linha do assistente, marca de visibilidade ou registro de raciocínio. Texto ao vivo pode ter aparecido, mas não volta após recarregar. `after_step` entrega marcadores sem texto final para essa etapa.

### Verificação do leitor :id=viewer-check

Com `details_viewer_check` ativo, Session verifica cada parte de cada linha REST projetada com o ator e escopo do leitor autenticado:

```lua
security.can("session.details.read", "session:<id>", {
    part = part,
    agent_id = agent_id,
    tool_id = tool_id,
    viewer_is_owner = viewer_is_owner,
})
```

`part` é `arguments`, `result`, `error` ou `timing` em uma linha de chamada, e `thinking` em uma linha do assistente. `agent_id` é o agente da linha. `tool_id` é o ID de registro da ferramenta; raciocínio não tem um. IDs ausentes são omitidos, então as políticas veem campos ausentes (`nexists`). `viewer_is_owner` compara o ID do ator leitor com o ID do usuário da sessão.

Uma negação, erro retornado ou lançado, ou ator ausente reduz a parte a `none`. Uma permissão nunca eleva limites salvos ou atuais. As decisões são armazenadas em cache apenas na mesma requisição e sessão para os mesmos argumentos. A verificação não concede acesso à sessão nem amplia o acesso do proprietário. Também cobre `latest_message` projetado e outras rotas REST com detalhes.

Eventos ao vivo contêm apenas descritores, mesmo em `full` e `available`. `summary` e `preview` são null, `has_full` é false e `masked_paths` está vazio. Textos de raciocínio e erro são omitidos; a duração é null. A prévia mascarada de uma aprovação pendente mantém sua exceção de consentimento. O raciocínio usa entrega efetiva `after_step` com marcadores sem conteúdo e duração final null. As capacidades anunciam `thinking_stream: false` e mantêm o modo configurado. Abrir uma linha ou caixa carrega histórico REST verificado.

Cada leitura do histórico grava um registro INFO estruturado com logger `session.details.audit` e mensagem `history read`. Ele contém exatamente `reader_id`, `session_id`, `details_revision`, `rows` e `at` (UTC RFC 3339). `rows` conta as linhas retornadas após filtrar as privadas, incluindo zero. O registro não contém conteúdo nem nomes de partes e não diz qual caixa foi aberta. No Session 0.9.0, uma falha de log não falha a leitura. A partir do Session 0.9.1, se o registro não puder ser gravado, a leitura falha com HTTP 500 e não retorna histórico. Com a verificação desativada não há registro. Uma última linha projetada, sozinha, não é uma auditoria de leitura do histórico.

### Atualização e reversão

Para Release 2, use Session 0.9.0, Web Host 1.0.75 (pacotes npm 0.0.75), `wippy/llm` 0.5.31 e `wippy/agent` 0.5.18. Implante o Host que carrega detalhes verificados antes de ativar `details_viewer_check`. Web Host 1.0.74 e anteriores mostram o conteúdo permitido ao vivo como indisponível até uma leitura do histórico com a verificação ativa. Um Host com Session antigo mantém o raciocínio desativado quando falta `session_show_thinking`.

Para atualizar para o Release 2, fixe `wippy/llm` 0.5.31, `wippy/agent` 0.5.18 e Session 0.9.0, e mude o aplicativo para a versão da facade que serve Web Host 1.0.75. Session e Host podem mudar em qualquer ordem. Web Host 1.0.75 com Session 0.8.x não mostra raciocínio do provedor. Web Host 1.0.74 com Session 0.9.0 ignora os fragmentos e campos de raciocínio. Ative `session_show_thinking` e `details_viewer_check` por último, depois que Web Host 1.0.75 servir o aplicativo.

Session 0.9.0 não lê mais `SESSION_SHOW_TOOL_DETAILS`. Um aplicativo que definiu essa variável de ambiente deve definir o parâmetro do pacote `session_show_tool_details` em seu lugar. Session 0.8.x também lê o parâmetro, portanto o aplicativo pode mudar antes da atualização.

Para reverter o Release 2, primeiro desative as configurações com `session_show_thinking: none` e `details_viewer_check: false`. Depois volte a facade para a versão que serve Web Host 1.0.74 e retorne as dependências `@wippy-fe/*` para `^0.0.74` com uma recompilação limpa do frontend. Em seguida, fixe Session 0.8.2, `wippy/agent` 0.5.17 e `wippy/llm` 0.5.30 com seus hashes de bloqueio.

A sequência de implantação e reversão abaixo aplica-se ao Release 1.

Implante primeiro Web Host 1.0.74, depois Session 0.8.0 e por último Agent 0.5.17. Aplicativos que exibem valores salvos fora do chat devem definir `session_show_tool_details: full` para manter os valores permitidos. Ferramentas privadas e campos sensíveis continuam ocultos.

Para reverter, fixe primeiro Agent em 0.5.16 e depois Session em 0.7.4. Em seguida, recompile os consumidores. Session 0.7.4 ignora as marcas de detalhes salvas. A reversão remove as correções de vazamentos, as regras de ferramentas privadas e a recusa de `all_strict`. Também remove as garantias de exibição do Release 1 e reduz a segurança.

## Configurações de aprovação de ferramentas

A aprovação nativa só está ativa com `enforce` e o trait de aprovação no agente ativo. `off` ignora o controle e registra as verificações ignoradas. Mantém a validação do trait, a ativação salva e o isolamento de artefatos. Opções inválidas do trait, incluindo chaves desconhecidas, encerram o turno com `tool_approval_config_invalid` antes da chamada ao modelo.

```yaml
traits:
  - id: wippy.session.traits:tool_approval
    context:
      require: marked
      approve_all: "off"
      timeout_seconds: 900
      max_requests_per_turn: 10
```

| Opção | Padrão | Valores |
|---|---|---|
| `require` | `marked` | `marked`, `all`, `all_strict` |
| `approve_all` | `off` | `off`, `batch`, `tool`, `session` |
| `timeout_seconds` | 900 | 30 a 3600 |
| `max_requests_per_turn` | 10 | 1 a 50 |
