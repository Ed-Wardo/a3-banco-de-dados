# A3 de Banco de Dados — Modelagem de um serviço de IPTV

**Autor:** Eduardo Nunes  
**Modalidade:** trabalho individual  
**Status:** protótipo implementado

## Objetivo e escopo

Modelar clientes, planos, canais e assinaturas de um serviço de IPTV. O protótipo usa PostgreSQL e uma aplicação Python no terminal para demonstrar três operações: contratar um plano, listar os canais liberados e cancelar a assinatura.

A base contém clientes, planos e canais fictícios. O protótipo simula a autorização para consultar o catálogo do plano. O e-mail digitado no terminal seleciona um cliente de demonstração.

## Domínio e regras de negócio

| ID | Regra | Onde é aplicada |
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
- O banco usa restrições para validar os estados `aberta`, `cancelada` e `expirada`, exigir vencimento posterior ao início e manter a data de cancelamento coerente com o estado.
- Um índice único parcial, filtrado pelo estado `aberta`, protege a regra de unicidade mesmo se duas sessões tentarem contratar ao mesmo tempo. A consulta de acesso verifica também as datas.
- As chaves estrangeiras da assinatura têm exclusão restrita para preservar o histórico. A aplicação usa uma conta com permissões limitadas às operações do protótipo. A seleção de clientes fictícios no terminal serve como contexto de demonstração.

## Execução local

Requisitos: Docker Desktop com Docker Compose e Python 3.13. Os comandos abaixo são para o PowerShell, na raiz do repositório.

### Preparar o banco

Abre o Docker Desktop e sobe o serviço. Se o PostgreSQL ainda estiver inicializando, aguarda e repete a consulta de conexão.

```powershell
docker compose up -d
docker compose exec -T db psql -U a3 -d a3_iptv -c 'SELECT current_database();'
```

Em um banco vazio, aplica os scripts na ordem abaixo. Executa a carga `02_seed.sql` apenas uma vez. Se reaplicares `04_rotinas.sql`, reaplica também `07_permissoes.sql` em seguida.

```powershell
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
Get-Content -Raw -Encoding UTF8 .\sql\01_schema.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off
Get-Content -Raw -Encoding UTF8 .\sql\02_seed.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off
Get-Content -Raw -Encoding UTF8 .\sql\04_rotinas.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off
Get-Content -Raw -Encoding UTF8 .\sql\05_indices.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off
Get-Content -Raw -Encoding UTF8 .\sql\07_permissoes.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off
```

Define uma senha local para a conta da aplicação. O comando pede a senha duas vezes, com a digitação oculta.

```powershell
docker compose exec db psql -U a3 -d a3_iptv -c '\password a3_app'
```

### Rodar o menu em Python

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r .\requirements.txt
.\.venv\Scripts\python.exe .\app.py
```

O app conecta ao banco `a3_iptv` em `127.0.0.1:5433` como `a3_app`. Quando pedir a senha do banco, digita a senha definida para essa conta.

## Demonstração

Logo após carregar a base, `ana@example.com` tem acesso a Arena Esporte e Canal Horizonte. Para demonstrar o ciclo de contratação e cancelamento, entra como `bruno@example.com` e usa as opções abaixo.

| Opção | Ação | Resultado esperado |
| --- | --- | --- |
| 1 | Listar canais antes de contratar | Nenhum canal liberado |
| 2 | Contratar o Plano Premium pelo ID exibido | Plano contratado |
| 1 | Listar canais | Esporte Total e Noticias 24h |
| 2 | Tentar contratar outro plano com a assinatura vigente | Contratação recusada |
| 3 | Cancelar assinatura | Cancelamento registrado no histórico |
| 1 | Listar canais novamente | Nenhum canal liberado |

O teste pelo menu grava uma contratação e um cancelamento. A Q08 mostra o cancelamento recente e a Q09 volta a incluir Bruno entre os clientes sem assinatura vigente.

### Integridade e permissões

- **Concorrência.** Com Bruno sem assinatura aberta, a primeira sessão executa `BEGIN;` e chama `contratar_plano`. A segunda sessão tenta contratar para o mesmo cliente e espera. Quando a primeira confirma com `COMMIT;`, a segunda recebe a mensagem de assinatura já aberta. O índice único parcial protege a mesma regra no banco.
- **Histórico e transações.** O trigger rejeita a alteração do estado de uma assinatura cancelada. Uma contratação em uma transação de teste pode ser desfeita com `ROLLBACK;`.
- **Privilégios.** O menu usa `a3_app` para consultar clientes, planos e a view. A contratação e o cancelamento passam pelas procedures. A consulta abaixo deve retornar `f` para a permissão de editar assinaturas diretamente.

```powershell
docker compose exec -T db psql -U a3 -d a3_iptv -c "SELECT has_table_privilege('a3_app', 'public.assinatura', 'UPDATE') AS pode_editar_diretamente;"
```

## Consultas SQL

```powershell
Get-Content -Raw -Encoding UTF8 .\sql\03_consultas.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off
```

| Consulta | Resultado |
| --- | --- |
| Q01 | Catálogo elegível por cliente |
| Q02 | Canais de cada plano, incluindo planos sem canais |
| Q03 | Assinantes vigentes por plano, incluindo zero |
| Q04 | Total de canais por categoria |
| Q05 | Ranking por assinantes vigentes, com empates |
| Q06 | Contratações mensais e diferença em relação ao mês anterior |
| Q07 | Assinaturas vigentes que vencem nos próximos sete dias |
| Q08 | Cancelamentos nos últimos 30 dias |
| Q09 | Clientes sem assinatura vigente |
| Q10 | Canais fora de todos os planos |

Na carga recém-executada, Básico e Premium têm dois assinantes vigentes cada, Essencial tem zero, Ana aparece na Q07 e Canal Ciencia aparece na Q10. As consultas de vigência e cancelamento usam a data da execução.

## Medição dos índices

O script usa tabelas temporárias com 50 mil registros fictícios por teste. Cada comparação usa a mesma consulta e os mesmos dados antes e depois de criar o índice. No teste de canais, a chave primária composta já existe nas duas medições.

```powershell
Get-Content -Raw -Encoding UTF8 .\sql\06_teste_indice.sql | docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off
```

| Busca | Linhas retornadas | Antes | Depois | Redução nesta rodada |
| --- | ---: | ---: | ---: | ---: |
| Assinaturas por cliente | 10 | 8,481 ms | 0,902 ms | 89,4% |
| Assinaturas por plano | 100 | 11,768 ms | 0,597 ms | 94,9% |
| Planos por canal | 100 | 12,189 ms | 0,221 ms | 98,2% |

Os três planos passaram de `Seq Scan` para `Bitmap Index Scan` seguido de `Bitmap Heap Scan`. Na execução, os acessos a buffers locais passaram de 256 para 12 na busca por cliente e de 256 para 102 em cada uma das outras buscas. Os tempos são de uma rodada em ambiente local, com dados sintéticos.

## Backup e restauração

O teste gera um backup lógico e restaura em um banco vazio no mesmo contêiner. Se `a3_iptv_restaurado` já existir, usa outro nome para a nova restauração e para a consulta de comparação.

```powershell
docker compose exec -T db pg_dump -U a3 -d a3_iptv -Fc -f /tmp/a3_iptv.dump
docker compose cp db:/tmp/a3_iptv.dump ..\a3_iptv.dump
docker compose exec -T db createdb -U a3 a3_iptv_restaurado
docker compose exec -T db pg_restore -U a3 -d a3_iptv_restaurado --single-transaction /tmp/a3_iptv.dump
```

```powershell
docker compose exec -T db psql -U a3 -d a3_iptv -c "SELECT COUNT(*) AS clientes FROM cliente; SELECT COUNT(*) AS assinaturas FROM assinatura;"
docker compose exec -T db psql -U a3 -d a3_iptv_restaurado -c "SELECT COUNT(*) AS clientes FROM cliente; SELECT COUNT(*) AS assinaturas FROM assinatura;"
```

Na execução registrada, o banco original e o restaurado devolveram **5 clientes e 5 assinaturas**. A contagem reflete o estado do banco no momento do backup, incluindo o histórico produzido pelos testes.

## Registro de uso de IA

| Artefato | Apoio recebido | Revisão e evidência |
| --- | --- | --- |
| README inicial | Perguntas para delimitar escopo e preparar a especificação | O autor definiu trabalho individual, catálogo fictício e cancelamento prévio para troca de plano |
| Modelo de dados | Proposta de entidades, cardinalidades e regras de vigência | O modelo foi aplicado nas cinco tabelas, com chave composta e restrições |
| Relatórios SQL | Proposta de consultas e de uma base com casos de fronteira | A base ampliada demonstrou empate no ranking, plano com zero assinantes e canal avulso |
| Docker Compose | Instrução para publicar a porta local do PostgreSQL | A primeira edição acusou erro de YAML. A indentação foi corrigida com o arquivo completo e a configuração passou a ser aplicada |
| Instruções de execução | Orientação para rodar consultas a partir do clone | A consulta encontrou um banco sem tabelas. Aplicar esquema e carga antes das consultas resolveu o erro |
| Aplicação Python | Exemplo de conexão e menu com Psycopg | O autor executou a consulta, a contratação e o cancelamento. A senha da conta de banco foi ajustada após uma falha de autenticação |
| Experimento de desempenho | Scripts com tabelas temporárias e comparações por índice | O autor executou os três ensaios e registrou os planos e tempos acima |

## Referência

A organização do documento segue o projeto didático [DespensaViva — A3 de Banco de Dados](https://github.com/giovanebarcelos/bd-sandbox/tree/main/class32/a3-despensaviva).
