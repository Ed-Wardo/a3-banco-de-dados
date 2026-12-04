# A3 de Banco de Dados — Modelagem de um serviço de IPTV

**Autor:** Eduardo Nunes  
**Modalidade:** trabalho individual  
**Tecnologias:** PostgreSQL 17 e Python 3.13 com Psycopg 3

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
| RN-06 | O cancelamento só pode ser registrado durante a vigência. Ele revoga o acesso após a confirmação da transação e preserva a assinatura no histórico. Uma assinatura cancelada é definitiva. | Procedure `cancelar_assinatura`, view e triggers de `assinatura` |
| RN-07 | Cada contratação ou cancelamento efetuado pelo menu grava um evento ligado à assinatura na mesma transação. Cada assinatura admite um evento de cada tipo. | Procedures `contratar_plano` e `cancelar_assinatura`, e restrição de unicidade em `evento_assinatura` |

Uma assinatura **aberta** ainda aguarda encerramento no registro. Uma assinatura **vigente** está aberta e dentro do intervalo `inicio_em ≤ agora < vence_em`. A distinção permite revogar o acesso no momento do vencimento, mesmo antes de atualizar o estado para `expirada`.

## Modelo de dados

![Diagrama entidade-relacionamento das seis tabelas do serviço de IPTV](docs/der.png)

O [arquivo PlantUML](docs/der.puml) contém a versão editável do diagrama, com as chaves e as cardinalidades mínimas e máximas.

### Decisões de modelagem

- O preço atual pertence ao plano. As datas e o estado pertencem à assinatura, pois variam a cada contratação.
- A tabela `plano_canal` representa o relacionamento muitos para muitos. Sua chave composta impede vínculos duplicados.
- A tabela `evento_assinatura` associa cada evento a uma assinatura e guarda o tipo e o momento da operação. A carga inicial inclui os eventos de contratação das assinaturas fictícias. Para volumes já preenchidos, o histórico começa a ser gravado após a atualização das rotinas.
- O banco usa restrições para validar os estados `aberta`, `cancelada` e `expirada`, exigir vencimento posterior ao início e manter a data de cancelamento coerente com o estado.
- Um índice único parcial, filtrado pelo estado `aberta`, protege a regra de unicidade mesmo se duas sessões tentarem contratar ao mesmo tempo. A consulta de acesso verifica também as datas.
- As chaves estrangeiras da assinatura têm exclusão restrita para preservar o histórico. A aplicação usa uma conta com permissões limitadas às operações do protótipo. A seleção de clientes fictícios no terminal serve como contexto de demonstração.

## Execução local

Requisito local: Docker com Docker Compose. Na raiz do repositório, abre o Docker Desktop (se estiveres no Windows ou macOS) e executa:

```sh
docker compose up -d --wait db
docker compose run --rm --build app
```

No primeiro uso de um volume vazio, a imagem PostgreSQL 17 executa em ordem os scripts `01_schema.sql`, `02_seed.sql`, `04_rotinas.sql`, `05_indices.sql` e `07_permissoes.sql`. O banco fica disponível com as tabelas, a view, os dados, as rotinas, o trigger, os índices e a conta `a3_app`. O segundo comando constrói e executa a aplicação em um contêiner Python, com o Psycopg instalado pela imagem.

O menu começa pedindo o e-mail do cliente. O Compose fornece a senha local de demonstração à aplicação. Para definir outras senhas na primeira inicialização de um volume, usa `A3_ADMIN_PASSWORD` e `A3_APP_PASSWORD` antes de subir o banco.

### Repetir a instalação em um banco separado

Se tua cópia já tem um volume preenchido, o PostgreSQL reutiliza os dados. Para testar a entrega do zero mantendo o banco de trabalho disponível, usa outro nome de projeto e outra porta local. Exemplo no PowerShell:

```powershell
$env:A3_DB_PORT = '5434'
docker compose -p a3-entrega up -d --wait db
docker compose -p a3-entrega run --rm --build app
```

Usa um nome de projeto novo a cada teste de inicialização limpa. Ao encerrar o ensaio, executa `docker compose -p a3-entrega down` e remove a variável temporária com `Remove-Item Env:A3_DB_PORT`.

### Atualizar um volume já inicializado

Para atualizar o esquema e as rotinas no teu banco de trabalho, executa os dois scripts abaixo. Eles preservam os dados existentes. Em versões anteriores, o esquema também renomeia as restrições e o índice único parcial.

```powershell
docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -f /sql/01_schema.sql -f /sql/04_rotinas.sql
```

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

Para conferir os dois eventos depois da demonstração com Bruno:

```powershell
docker compose exec -T db psql -U a3 -d a3_iptv -c "SELECT e.tipo, e.ocorrido_em FROM evento_assinatura e JOIN assinatura a USING (assinatura_id) JOIN cliente c USING (cliente_id) WHERE c.email = 'bruno@example.com' ORDER BY e.evento_id;"
```

### Integridade e permissões

- **Concorrência.** Com Bruno sem assinatura aberta, a primeira sessão executa `BEGIN;` e chama `contratar_plano`. A segunda sessão tenta contratar para o mesmo cliente e espera. Quando a primeira confirma com `COMMIT;`, a segunda recebe a mensagem de assinatura já aberta. O índice único parcial protege a mesma regra no banco.
- **Histórico e transações.** Um trigger rejeita mudanças de estado em assinaturas canceladas. Outro rejeita cancelamentos com data anterior a `inicio_em` ou a partir de `vence_em`, inclusive por `INSERT` direto. O menu executa `commit()` antes de confirmar a contratação ou o cancelamento. Se o banco rejeitar a operação, `rollback()` desfaz as alterações e permite continuar no menu. O menu encerra também as transações de leitura antes de aguardar a próxima entrada.
- **Privilégios.** O menu usa `a3_app` para consultar clientes, planos e a view. A contratação e o cancelamento passam pelas procedures. A consulta abaixo deve retornar `f` para a permissão de editar assinaturas diretamente.

```powershell
docker compose exec -T db psql -U a3 -d a3_iptv -c "SELECT has_table_privilege('a3_app', 'public.assinatura', 'UPDATE') AS pode_editar_diretamente;"
```

Os erros de regra de negócio têm códigos SQLSTATE estáveis. O menu exibe a mensagem associada e a suíte confere os códigos.

| SQLSTATE | Regra que impediu a operação |
| --- | --- |
| `P1001` | O cliente informado para a contratação não existe. |
| `P1002` | O cliente já tem uma assinatura aberta. |
| `P1003` | O cliente não tem uma assinatura vigente para cancelar. |
| `P1004` | Uma assinatura cancelada não pode mudar de estado. |
| `23514` | Violação de uma regra de validação. O nome `ck_assinatura_cancelamento_na_vigencia` identifica a data de cancelamento fora da vigência. |

## Consultas SQL

```powershell
docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off -f /sql/03_consultas.sql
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

## Testes automatizados

Numa instalação recém-inicializada, antes de usar o menu, executa os comandos abaixo na raiz do repositório. O Docker prepara também o ambiente Python dos testes.

```powershell
docker compose up -d --wait
docker compose run --rm testes
```

A suíte executa 23 testes. Ela confere as restrições, as mensagens de erro das procedures, o histórico, os triggers, o rollback, as permissões e os resultados das consultas Q01 a Q10. O resumo termina com `Ran 23 tests` e `OK` quando tudo passa.

Cada teste usa rollback para preservar as linhas nas tabelas. Os identificadores gerados durante os testes podem deixar lacunas na sequência. As verificações esperam os dados da carga inicial e datas de assinatura recentes. Se já usaste o menu ou se o volume é antigo, usa o procedimento **Repetir a instalação em um banco separado** e troca o comando do menu por `docker compose -p a3-entrega run --rm testes`.

## Medição dos índices

O script usa tabelas temporárias com 50 mil registros fictícios por teste. Cada comparação usa a mesma consulta e os mesmos dados antes e depois de criar o índice. No teste de canais, a chave primária composta já existe nas duas medições.

```powershell
docker compose exec -T db psql -U a3 -d a3_iptv -v ON_ERROR_STOP=1 -P pager=off -f /sql/06_teste_indice.sql
```

| Busca | Linhas retornadas | Antes | Depois | Redução nesta rodada |
| --- | ---: | ---: | ---: | ---: |
| Assinaturas por cliente | 10 | 8,481 ms | 0,902 ms | 89,4% |
| Assinaturas por plano | 100 | 11,768 ms | 0,597 ms | 94,9% |
| Planos por canal | 100 | 12,189 ms | 0,221 ms | 98,2% |

Os três planos de execução passaram de `Seq Scan` para `Bitmap Index Scan` seguido de `Bitmap Heap Scan`. Na execução, os acessos a buffers locais passaram de 256 para 12 na busca por cliente e de 256 para 102 em cada uma das outras buscas. Os tempos são de uma rodada em ambiente local, com dados sintéticos.

### Plano de execução registrado

Trechos copiados da medição do filtro `cliente_id = 2`. As três saídas completas estão em [evidencias/indices.txt](evidencias/indices.txt).

```text
ANTES DO ÍNDICE
 Seq Scan on assinatura_teste  (cost=0.00..881.00 rows=10 width=8) (actual time=0.031..8.338 rows=10 loops=1)
   Filter: (cliente_id = 2)
   Rows Removed by Filter: 49990
   Buffers: local hit=256
 Planning:
   Buffers: shared hit=13
 Planning Time: 2.090 ms
 Execution Time: 8.481 ms

DEPOIS DO ÍNDICE
 Bitmap Heap Scan on assinatura_teste  (cost=4.37..38.56 rows=10 width=8) (actual time=0.392..0.417 rows=10 loops=1)
   Recheck Cond: (cliente_id = 2)
   Heap Blocks: exact=10
   Buffers: local hit=10 read=2
   ->  Bitmap Index Scan on assinatura_teste_cliente_id_idx  (cost=0.00..4.37 rows=10 width=0) (actual time=0.298..0.299 rows=10 loops=1)
         Index Cond: (cliente_id = 2)
         Buffers: local read=2
 Planning:
   Buffers: shared hit=15, local read=1
 Planning Time: 1.084 ms
 Execution Time: 0.902 ms
```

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

## Dificuldades e aprendizados

- **Inicialização do banco.** Após clonar o projeto e abrir um banco local novo, a primeira execução das consultas falhou porque a tabela `cliente` ainda não existia. O Compose passou a aplicar o esquema, a carga, as rotinas, os índices e as permissões em ordem quando encontra um volume vazio.
- **Porta ocupada no Windows.** A porta sugerida para a primeira execução isolada já estava em uso. A variável `A3_DB_PORT` permitiu subir a base de testes em outra porta e preservar o ambiente de trabalho.
- **Transações.** A assinatura e o evento correspondente precisam ser gravados em conjunto. A verificação com rollback mostrou que é possível desfazer os dois registros e continuar usando o menu após uma operação recusada.
- **Índices.** Comparar a mesma consulta sobre os mesmos dados permitiu ver a mudança de estratégia no plano. O ganho foi medido no ambiente de teste e depende da distribuição dos registros e da consulta.

## Uso de IA

O apoio registrado foi do ChatGPT (Klaus e Codex). O modelo exato das sessões e as skills da disciplina utilizadas não foram identificados no registro do trabalho. O [opencode.json](opencode.json) segue o modelo de configuração da disciplina e está incluído para uso no repositório.

| Artefato | Pedido | Erro ou omissão no apoio | Revisão e correção |
| --- | --- | --- | --- |
| README inicial | Delimitar o escopo e organizar a especificação | A primeira revisão cobriu a inicialização automática sem conferir a rubrica completa | O README foi revisto para incluir os critérios de modelagem, testes, desempenho e registro de IA |
| Modelo de dados | Propor entidades e regras de vigência | A primeira versão tinha cinco entidades, abaixo do mínimo da rubrica | Foi acrescentada `evento_assinatura`. O DER passou a incluir a sexta entidade e os vínculos |
| Consultas | Escrever dez consultas e propor dados de exemplo | A orientação para rodar as consultas após clonar pulou a criação do esquema | O erro de tabela ausente foi reproduzido e a carga dos scripts passou a ser automática no Compose |
| Docker Compose | Separar o ambiente de testes do banco de trabalho | A porta local `5434`, sugerida como exemplo, já estava ocupada no ambiente do autor | O teste foi executado em outra porta por meio de `A3_DB_PORT` |
| Procedures e triggers | Validar contratação e cancelamento | As primeiras procedures escreviam apenas em `assinatura` | Ambas passaram a registrar eventos na mesma transação. Os testes cobrem sucesso, recusa e rollback |
| Aplicação Python | Criar um menu com Psycopg e parâmetros | A conta de aplicação falhou na primeira tentativa de autenticação | A configuração da conta foi corrigida e o autor executou a consulta, a contratação e o cancelamento |
| Índices e desempenho | Interpretar os resultados de `EXPLAIN (ANALYZE, BUFFERS)` | — | O autor executou os três ensaios e guardou as saídas de terminal. Os tempos do README vieram dessas medições |

A IA ajudou a transformar as regras do domínio em SQL e a interpretar os planos de execução. As principais omissões ocorreram na leitura inicial da rubrica e nos passos de execução. Em outro projeto, a revisão começaria pelo enunciado completo e pela execução em um clone limpo antes da preparação da entrega.

## Referência

A organização do documento segue o projeto didático [DespensaViva — A3 de Banco de Dados](https://github.com/giovanebarcelos/bd-sandbox/tree/main/class32/a3-despensaviva).
