---
title: "Sessões"
description: "Detalhes de ferramentas, aprovação e compatibilidade no Release 1."
---

# Sessões

## Detalhes de chamadas de ferramentas

Release 1 inclui detalhes de chamadas no Session 0.8.0 com Web Host 1.0.74. Com a aprovação ativa, use Agent 0.5.17. A exibição de raciocínio, `thinking_display` e a verificação do leitor pertencem ao Release 2 e não estão disponíveis no Release 1.

Defina os requisitos na dependência `wippy/session`. O Host lê as configurações de `GET /api/v1/sessions/capabilities`. Não há uma configuração separada na facade.

| Requisito | Variável de ambiente | Padrão | Valores |
|---|---|---|---|
| `session_show_tool_details` | `SESSION_SHOW_TOOL_DETAILS` | `none` | `none`, `summary`, `full` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

Em `session_show_tool_details`, o booleano `true` e a string `"true"` são lidos como `full`. `false` e `"false"` são lidos como `none`. Um valor ausente usa `none` sem aviso. Valores vazios ou inválidos usam `none` e registram um aviso durante a leitura. Os valores diferenciam maiúsculas de minúsculas e não removem espaços. Em `tool_approval_enforcement`, qualquer valor diferente de `off` é lido como `enforce`.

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

### Atualização e reversão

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
