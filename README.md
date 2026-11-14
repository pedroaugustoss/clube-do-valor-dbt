# Clube do Valor — Case Técnico de Engenharia de Dados

Projeto dbt Core + DuckDB para transformar os seeds `transactions.csv` e
`clients.csv` em modelos analíticos rastreáveis, documentados e testados.

## 1. Objetivo e decisões de arquitetura

A solução utiliza três camadas:

- **Staging:** padroniza nomes, tipos e valores; preserva os registros e adiciona
  indicadores de qualidade.
- **Intermediate:** enriquece transações com o cadastro canônico e aplica regras
  de elegibilidade e detecção de possíveis duplicidades.
- **Marts:** publica fatos, dimensão de clientes e posição líquida por cliente/ativo.

Os arquivos CSV originais são preservados. Não há alteração manual nem exclusão
silenciosa dos registros problemáticos.

### Política de qualidade

1. `T021`: cliente ausente. Permanece no staging, é sinalizada e não alimenta a fato.
2. `T037`: quantidade negativa em uma compra. Permanece no staging, é sinalizada e
   não alimenta a fato.
3. `T035` e `T036`: possuem IDs distintos, mas os mesmos atributos de negócio.
   São marcadas como possíveis duplicidades; não são removidas automaticamente.
4. `C1` e `C6`: possuem registros cadastrais repetidos. O staging mantém ambos.
   A dimensão escolhe deterministicamente um registro canônico por cliente,
   priorizando cadastro com cidade preenchida.
5. Posições negativas: são exceções de negócio. O teste singular retorna as linhas
   afetadas com severidade `warn`, sem corrigir artificialmente a posição.

**Importante:** `warn` significa que o teste encontrou uma exceção e a reportou,
mas não transforma essa exceção conhecida em falha bloqueante da execução.
Os testes estruturais dos marts continuam com severidade padrão `error`.

## 2. Pré-requisitos no Windows

Recomendado:
- Windows 10/11
- Python 3.11 ou 3.12
- PowerShell
- Git (opcional, para publicar no GitHub)

Verifique a instalação:

```powershell
py --version
git --version
```

## 3. Criar e ativar o ambiente virtual

Abra o PowerShell na pasta raiz do projeto:

```powershell
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
```

Se o PowerShell bloquear a ativação do ambiente virtual, execute na sessão atual:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv\Scripts\Activate.ps1
```

Confirme as versões:

```powershell
dbt --version
```

## 4. Configurar o profile do dbt

O dbt procura o profile no diretório do usuário. No PowerShell:

```powershell
New-Item -ItemType Directory -Force "$HOME\.dbt"
Copy-Item ".\profiles.yml.example" "$HOME\.dbt\profiles.yml" -Force
```

O profile usa DuckDB local, com arquivo `dev.duckdb` na pasta em que os comandos
dbt são executados. Não é necessário criar servidor ou usuário de banco.

Valide a configuração:

```powershell
dbt debug
```

## 5. Executar o projeto

Na raiz do repositório:

```powershell
dbt seed
dbt run
dbt test
```

Comandos adicionais:

```powershell
dbt docs generate
dbt docs serve --port 8080
```

Abra `http://localhost:8080` para navegar pela documentação.

Para reconstruir os modelos incrementais desde o início:

```powershell
dbt run --full-refresh
```

`--full-refresh` recria o modelo incremental. Não é necessário em toda execução.

## 6. Entendendo os modelos

### Seeds

- `transactions`: compras e vendas recebidas.
- `clients`: cadastro recebido.

`dbt seed` carrega os CSVs para o DuckDB. Os tipos de coluna estão declarados
em `dbt_project.yml`.

### Staging

- `stg_transactions`: converte tipos, normaliza textos e cria indicadores
  (`has_client_id`, `has_valid_quantity`, `is_valid_for_analytics` etc.), preservando
  todas as linhas para auditoria.
- `stg_transactions_valid`: visão filtrada para consumidores que exigem somente
  transações tecnicamente válidas; as linhas rejeitadas continuam em `stg_transactions`.
- `stg_clients`: converte tipos, conta registros por cliente e define
  `client_record_rank` com ordenação determinística.

O staging não apaga linhas. A regra de elegibilidade é aplicada adiante.

### Intermediate

`int_transactions` associa cada transação ao cadastro canônico, sem multiplicar
linhas por duplicidades cadastrais. Também calcula `is_suspected_duplicate`.

A detecção de possível duplicidade não usa `transaction_id`, pois o objetivo é
encontrar IDs diferentes com atributos de negócio coincidentes. Isso é um alerta,
não uma prova de duplicidade.

### Marts

- `fact_transactions`: somente transações elegíveis; incremental.
- `dim_clients`: um registro por `client_id`.
- `mart_client_portfolio`: posição líquida por cliente/ativo.

A posição é calculada como:

```text
net_quantity = SUM(BUY quantity) - SUM(SELL quantity)

net_invested_amount =
    SUM(BUY quantity * unit_price)
    - SUM(SELL quantity * unit_price)
```

`net_invested_amount` representa fluxo financeiro líquido histórico. Não representa
o valor de mercado atual da carteira, pois não há cotações no conjunto de entrada.

## 7. Estratégia incremental

`fact_transactions` utiliza:
- `transaction_id` como `unique_key`;
- `transaction_date` como controle temporal;
- estratégia `delete+insert`;
- janela móvel de sete dias.

A janela reprocessa datas recentes para absorver chegadas atrasadas e correções
recentes. O `unique_key` evita duplicação do mesmo ID no destino.

Trade-off: alterações retroativas com mais de sete dias não serão capturadas por
essa janela automaticamente. Em produção, a janela deve ser definida com base no
SLA de atraso da fonte; alternativamente, pode-se usar `updated_at`, CDC ou uma
tabela de controle de ingestão.

## 8. Testes

### Genéricos

O `schema.yml` contém testes `not_null`, `unique`, `accepted_values` e
`relationships` nas colunas e modelos em que essas regras fazem sentido.

### Singulares

- `assert_no_negative_position.sql`: retorna posições negativas.
- `assert_no_invalid_transactions.sql`: retorna transações tecnicamente inválidas.
- `assert_suspected_duplicate_transactions.sql`: retorna possíveis duplicidades.
- `assert_duplicate_client_records.sql`: retorna cadastros repetidos.

Os testes singulares de qualidade/exceção estão em `warn`, pois os arquivos de
entrada contêm deliberadamente esses casos. Os testes estruturais permanecem
bloqueantes.

Para inspecionar os registros de falha armazenados, consulte as relações
`<nome_do_teste>__dbt_tmp`/relações de falhas criadas pelo dbt, conforme o
adaptador e a configuração. Também é possível executar o SQL de cada teste
diretamente como consulta no DuckDB.

## 9. Como investigar os resultados

Depois da execução, consulte:

```sql
-- Transações sinalizadas no staging
select *
from staging.stg_transactions
where not is_valid_for_analytics;

-- Possíveis duplicidades
select *
from intermediate.int_transactions
where is_suspected_duplicate;

-- Posições negativas
select *
from marts.mart_client_portfolio
where net_quantity < 0;

-- Clientes duplicados na origem
select *
from staging.stg_clients
where has_duplicate_client_id;
```

A macro `generate_schema_name.sql` faz com que os schemas customizados sejam exatamente
`staging`, `intermediate` e `marts`, em vez de concatená-los ao schema base do profile.
Isso mantém os nomes usados nos exemplos de consulta consistentes.

## 10. Limitações conhecidas e próximos passos de produção

- A identificação de duplicidade por atributos iguais é heurística. A confirmação
  depende de uma chave de negócio ou evidência do sistema transacional.
- O cadastro canônico prioriza cidade preenchida e depois data/nome/UF. Em produção,
  a regra deve considerar timestamp de atualização, origem confiável e histórico.
- A janela incremental de sete dias é uma decisão operacional configurável.
- Não há preço de mercado dos ativos; portanto, não calculamos patrimônio a mercado.
- O case não fornece uma tabela de ordens, liquidação, taxas ou eventos corporativos.
- Em produção, incluiríamos monitoramento de volume, freshness, lineage, alertas,
  controle de acesso, CI/CD e observabilidade.

## 11. Publicação no GitHub

```powershell
git init
git add .
git commit -m "feat: implementa case de engenharia de dados com dbt e DuckDB"
git branch -M main
git remote add origin https://github.com/SEU_USUARIO/clube-do-valor-dbt.git
git push -u origin main
```

Antes de publicar, confirme que `dev.duckdb`, `.venv`, `target/` e logs não estão
versionados (estão cobertos pelo `.gitignore`).

## 12. Roteiro sugerido para o vídeo (até 5 minutos)

1. Contexto e arquitetura em camadas.
2. Seeds e problemas identificados na origem.
3. Indicadores de qualidade no staging.
4. Join com cliente canônico e regra de elegibilidade.
5. Fato incremental, dimensão e carteira.
6. Testes: diferenciar erros bloqueantes de alertas de qualidade.
7. Execução dos comandos e documentação.

A mensagem central: os dados problemáticos não foram apagados nem corrigidos
artificialmente; foram preservados, classificados e impedidos de contaminar os
indicadores analíticos.
