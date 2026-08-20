# Ambiente de Desenvolvimento — Banco de Dados Relacional

Ambiente pré-configurado com **Docker**, **MySQL 8**, **phpMyAdmin** e **Excalidraw** para a disciplina de **Banco de Dados Relacional (TSI33D-TSI3)** da UTFPR Campus Guarapuava.

---

> [!IMPORTANT]
> ### ⚠️ Você ainda NÃO tem o Docker instalado na máquina?
> Se você está em um computador novo, no laboratório ou no seu notebook pessoal com **Ubuntu / Linux Mint** e ainda não possui o Docker e Docker Compose instalados, você **DEVE** executar o script de instalação automatizada antes de tentar rodar o projeto.

---

## ⚡ Passo 1: Instalação e Configuração do Docker (Apenas 1 vez por máquina)

Escolha **uma das duas formas** abaixo para instalar e configurar tudo automaticamente:

### Opção A: Comando único direto da internet (Mais rápido)
Abra o terminal e execute:

```bash
curl -fsSL https://raw.githubusercontent.com/MarceloVichar/base-banco-sql-docker/main/setup.sh | bash
```

### Opção B: Executar o arquivo local (Se você já clonou este repositório)
Se você já clonou ou baixou os arquivos, é necessário conceder permissão de execução ao script antes de rodar:

```bash
# 1. Conceder permissão de execução ao script
chmod +x setup.sh

# 2. Executar o instalador
./setup.sh
```

### 🔑 O que o script faz e como funcionam as permissões:
- **Verificações inteligentes:** Se o Docker já estiver instalado e funcionando, ele pula as etapas de download e apenas valida o ambiente.
- **Permissão de usuário (Grupo Docker):** O script adiciona automaticamente o seu usuário ao grupo `docker`. Isso permite que você execute comandos como `docker compose up -d` **sem precisar de `sudo`**.
- **Aplicar permissão:** Se o instalador solicitar, basta rodar `newgrp docker` no terminal ou fazer logout/login na sua conta do sistema.

---

## 🚀 Passo 2: Subir o Banco TechStore e Serviços

Com o Docker instalado, dentro da pasta do projeto, execute:

```bash
docker compose up -d
```

### Parar os serviços
Para parar os containers sem perder suas alterações ou dados criados em aula:

```bash
docker compose down
```

---

## 🌐 Serviços e Acessos

| Serviço | Endereço | Descrição | Credenciais |
| :--- | :--- | :--- | :--- |
| **phpMyAdmin** | [http://localhost:8080](http://localhost:8080) | Interface web visual para gerenciar o MySQL | Já conecta autenticado |
| **Excalidraw** | [http://localhost:8081](http://localhost:8081) | Quadro branco para desenho de DER e modelo lógico | Sem necessidade de login |
| **MySQL 8** | `localhost:3306` | Porta direta para conexão via IDEs ou terminal | Usuário: `root` \| Senha: `root`<br>Usuário: `aluno` \| Senha: `aluno123` |

---

## 💾 Persistência de Dados & Inicialização

- **Primeira execução:** O MySQL executa automaticamente o script [`init.sql`](init.sql), criando o banco de dados `techstore`, todas as tabelas e o dataset completo.
- **Persistência garantida:** Os dados são armazenados no volume Docker nomeado `techstore_mysql_data`. Suas tabelas criadas em aula, inserts e alterações **NÃO** serão apagadas ao reiniciar o computador ou dar `docker compose down`.
- **Como resetar para o estado de fábrica:** Caso queira limpar tudo e voltar ao banco de dados original do início da disciplina:
  ```bash
  ./reset.sh
  ```
  *(Ou manualmente: `docker compose down -v && docker compose up -d`)*.

---

## 🛒 O Banco de Dados de Referência: TechStore

O **TechStore** simula uma loja virtual completa de tecnologia e é utilizado em todos os exemplos de aula, listas de exercícios e atividades práticas.

### 📐 Modelo Relacional (Diagrama Simplificado)

```
[categorias] (1) ────< (N) [produtos] (1) ────< (N) [itens_pedido]
                                                          ^
                                                          | (N)
                                                          |
[clientes]   (1) ─────────────────────────────< (N) [pedidos]
```

### 📋 Estrutura das Tabelas & Estatísticas do Dataset

- **`categorias` (9 registros):** Informática, Smartphones, Áudio/Vídeo, Games, Periféricos, Hardware, Livros, Móveis e Softwares.
- **`clientes` (25 registros):** Clientes com compras recorrentes, compras únicas e clientes cadastrados sem pedidos (perfeitos para `LEFT JOIN` e `NOT IN`).
- **`produtos` (30 registros):** Preços variando de R$ 79,90 a R$ 7.499,00, diferentes níveis de estoque (incluindo produtos com estoque zero e produtos sem histórico de vendas).
- **`pedidos` (35 registros):** Distribuídos entre 2025 e 2026, com status diversificados (`'entregue'`, `'enviado'`, `'pago'`, `'pendente'`, `'cancelado'`).
- **`itens_pedido` (80+ registros):** Carrinhos variados (compras simples e pedidos com múltiplos itens e quantidades).

---

## 🔍 Exemplos de Consultas para Praticar no phpMyAdmin

Abra [http://localhost:8080](http://localhost:8080), selecione o banco `techstore` na barra lateral esquerda e clique na aba **SQL**:

### 1. Produtos mais caros com suas categorias (`INNER JOIN` + `ORDER BY`)
```sql
SELECT 
    p.id,
    p.nome AS produto,
    c.nome AS categoria,
    p.preco,
    p.estoque
FROM produtos p
INNER JOIN categorias c ON p.categoria_id = c.id
ORDER BY p.preco DESC
LIMIT 10;
```

### 2. Clientes que NUNCA fizeram nenhum pedido (`LEFT JOIN` com `IS NULL`)
```sql
SELECT 
    c.id,
    c.nome,
    c.email,
    c.cidade,
    c.data_cadastro
FROM clientes c
LEFT JOIN pedidos p ON c.id = p.cliente_id
WHERE p.id IS NULL;
```

### 3. Faturamento total e ticket médio por cliente VIP (`GROUP BY` + `HAVING`)
```sql
SELECT 
    cli.nome AS cliente,
    cli.cidade,
    COUNT(DISTINCT p.id) AS total_pedidos,
    SUM(ip.quantidade * ip.preco_unitario) AS total_gasto,
    ROUND(AVG(ip.quantidade * ip.preco_unitario), 2) AS ticket_medio_item
FROM clientes cli
INNER JOIN pedidos p ON cli.id = p.cliente_id
INNER JOIN itens_pedido ip ON p.id = ip.pedido_id
WHERE p.status = 'entregue'
GROUP BY cli.id, cli.nome, cli.cidade
HAVING total_gasto > 2000
ORDER BY total_gasto DESC;
```

### 4. Vendas consolidadas por ano e mês (`YEAR` + `MONTH` + `SUM`)
```sql
SELECT 
    YEAR(p.data_pedido) AS ano,
    MONTH(p.data_pedido) AS mes,
    COUNT(DISTINCT p.id) AS total_pedidos,
    SUM(ip.quantidade * ip.preco_unitario) AS faturamento_mes
FROM pedidos p
INNER JOIN itens_pedido ip ON p.id = ip.pedido_id
WHERE p.status <> 'cancelado'
GROUP BY YEAR(p.data_pedido), MONTH(p.data_pedido)
ORDER BY ano, mes;
```

---

## 🎨 Diagramação no Excalidraw

Acesse [http://localhost:8081](http://localhost:8081) para desenhar diagramas conceituais (DER) e lógicos.  
- Salve seus arquivos `.excalidraw` na pasta `diagramas/` do seu repositório para manter seus modelos versionados.
