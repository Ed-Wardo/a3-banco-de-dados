# A3 de Banco de Dados — Modelagem de um serviço de IPTV

**Autor:** Eduardo Nunes  
**Modalidade:** trabalho individual  
**Status:** esquema PostgreSQL, dados de demonstração e consulta de catálogo

## Objetivo e escopo

Modelar clientes, planos, canais e assinaturas de um serviço de IPTV. O protótipo usa PostgreSQL e uma aplicação Python no terminal para demonstrar três operações: contratar um plano, listar os canais liberados e cancelar a assinatura.

A base contém clientes, planos e canais fictícios, cadastrados previamente. No protótipo, o acesso é representado pela autorização para obter o catálogo do plano. A demonstração ocorre no terminal, com dados de teste.

## Domínio e regras de negócio

| ID | Regra | Onde será aplicada |
| --- | --- | --- |
| RN-01 | Cada assinatura pertence a um cliente e a um plano. Ambos podem estar associados a várias assinaturas ao longo do tempo. | Chaves estrangeiras de `assinatura` |
| RN-02 | Um plano pode oferecer vários canais e um canal pode aparecer em vários planos. Cada par plano–canal é único. | Chave primária composta de `plano_canal` |
| RN-03 | Cada cliente pode ter uma única assinatura aberta por vez. Para trocar de plano durante a vigência, o cliente cancela a assinatura atual e faz uma nova contratação. | Procedure `contratar_plano` e índice único parcial em `assinatura` |
| RN-04 | A listagem retorna apenas os canais do plano associado à assinatura vigente do cliente em atendimento. Sem assinatura vigente, o resultado é vazio. | View de catálogo elegível e consulta parametrizada da aplicação |
| RN-05 | A vigência começa em `inicio_em` e termina no instante `vence_em`. O vencimento bloqueia o acesso imediatamente. Se a assinatura vencida ainda estiver registrada como aberta, a próxima contratação a encerra na mesma transação em que cria a nova. | View de catálogo elegível e procedure `contratar_plano` |
| RN-06 | O cancelamento registra o instante da operação, revoga o acesso após a confirmação da transação e preserva a assinatura no histórico. Uma assinatura cancelada é definitiva. | Procedure `cancelar_assinatura`, view e trigger de atualização |

Uma assinatura **aberta** ainda aguarda encerramento no registro. Uma assinatura **vigente** está aberta e dentro do intervalo `inicio_em ≤ agora < vence_em`. A distinção permite revogar o acesso no momento do vencimento, mesmo antes de atualizar o estado para `expirada`.

## Modelo de dados

```mermaid
erDiagram
    CLIENTE ||--o{ ASSINATURA : contrata
    PLANO ||--o{ ASSINATURA : identifica
    PLANO ||--o{ PLANO_CANAL : inclui
    CANAL ||--o{ PLANO_CANAL : integra

    CLIENTE {
        int cliente_id PK
        text nome
        text email
    }
    PLANO {
        int plano_id PK
        text nome
        numeric preco
    }
    CANAL {
        int canal_id PK
        text nome
        text categoria
    }
    ASSINATURA {
        int assinatura_id PK
        int cliente_id FK
        int plano_id FK
        timestamptz inicio_em
        timestamptz vence_em
        timestamptz cancelada_em
        text estado
    }
    PLANO_CANAL {
        int plano_id PK, FK
        int canal_id PK, FK
    }
```

### Decisões de modelagem

- O preço atual pertence ao plano. As datas e o estado pertencem à assinatura, pois variam a cada contratação.
- A tabela `plano_canal` representa o relacionamento muitos para muitos. Sua chave composta impede vínculos duplicados.
- O banco usará restrições para validar os estados `aberta`, `cancelada` e `expirada`, exigir vencimento posterior ao início e manter a data de cancelamento coerente com o estado.
- Um índice único parcial, filtrado pelo estado `aberta`, protege a regra de unicidade mesmo se duas sessões tentarem contratar ao mesmo tempo. A consulta de acesso verifica também as datas.
- As chaves estrangeiras da assinatura terão exclusão restrita para preservar o histórico. A aplicação usará uma conta com permissões limitadas às operações do protótipo. A seleção de clientes fictícios no terminal serve como contexto de demonstração.

## Execução local

Abre o Docker Desktop e executa os comandos abaixo no PowerShell, na pasta do projeto. A carga de demonstração deve ser aplicada uma vez em um banco vazio.

```powershell
docker compose up -d
docker compose exec db psql -U a3 -d a3_iptv -c 'SELECT current_database();'
Get-Content -Raw .\sql\01_schema.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1
Get-Content -Raw .\sql\02_seed.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1
Get-Content -Raw .\sql\03_consultas.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1
```

Se o comando de conexão indicar que o PostgreSQL ainda está iniciando, espera alguns segundos e repete a conexão. A consulta do catálogo deve mostrar dois canais para Ana e um campo nulo para Bruno, que está sem assinatura.

| Arquivo | Conteúdo |
| --- | --- |
| `compose.yaml` | Ambiente local com PostgreSQL 17 e volume persistente |
| `sql/01_schema.sql` | Cinco tabelas, restrições, índice de unicidade e view |
| `sql/02_seed.sql` | Dados fictícios de demonstração |
| `sql/03_consultas.sql` | Primeira consulta da A3, com o catálogo de canais por cliente |

As próximas entregas são as consultas restantes, as rotinas de contratação e cancelamento, a aplicação Python e as evidências de execução.

## Demonstração e critérios de aceite

| Cenário | Resultado esperado |
| --- | --- |
| Consultar o catálogo antes de contratar | Nenhum canal é liberado |
| Contratar um plano e consultar o catálogo | A lista contém exatamente os canais daquele plano |
| Tentar contratar outro plano com a assinatura vigente | A operação é rejeitada e a assinatura original continua vigente |
| Cancelar e consultar o catálogo novamente | O catálogo fica vazio e a assinatura permanece no histórico |
| Contratar outro plano após cancelar | Uma nova assinatura é criada e o catálogo passa a refletir o novo plano |
| Consultar no instante do vencimento ou depois | Nenhum canal é liberado |
| Tentar reativar uma assinatura cancelada | O banco rejeita a alteração |
| Tentar contratar simultaneamente em duas sessões | Apenas uma assinatura permanece aberta |
| Desfazer uma contratação com `ROLLBACK` | A assinatura criada na transação deixa de existir |

## Consultas e evidências da A3

As dez consultas previstas cobrem catálogo por cliente, canais por plano, assinantes por plano incluindo zeros, canais por categoria, ranking de planos, variação mensal de contratações, vencimentos próximos, cancelamentos no período, clientes sem assinatura vigente e canais fora de qualquer plano.

O desempenho será avaliado com `EXPLAIN (ANALYZE, BUFFERS)` antes e depois dos índices em `assinatura(cliente_id)`, `assinatura(plano_id)` e `plano_canal(canal_id)`. As comparações usarão a mesma massa e os mesmos parâmetros. A recuperação será demonstrada com um backup lógico restaurado em um banco descartável e conferido por consulta.

## Registro de uso de IA

| Artefato | Apoio recebido | Revisão e evidência |
| --- | --- | --- |
| README inicial | Perguntas para delimitar o escopo e redação da especificação com base nas respostas do autor. | O autor definiu o tema, o fluxo no terminal e o cancelamento prévio para troca de plano. A validação da implementação será registrada junto aos testes. |

Os registros seguintes vão documentar o pedido, a resposta, a revisão humana e a evidência correspondente. Quando houver erro, o registro indicará como foi identificado e corrigido.

## Referência

A organização do documento segue o projeto didático [DespensaViva — A3 de Banco de Dados](https://github.com/giovanebarcelos/bd-sandbox/tree/main/class32/a3-despensaviva), em especial o vínculo entre regras de negócio e mecanismos do banco.
