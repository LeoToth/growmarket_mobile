# GrowMarket Mobile

Projeto Semestral de Programação para Dispositivos Móveis (USCS), Prof. Me. Raphael Lopes de Souza.

Grupo: Emily Ishimoto, Guilherme Santos, Leonardo Toth, Lucas Fernandes e Maria Eduarda Alves.

## Sobre o projeto

A Lojinha da Vits vende roupas femininas pelo Instagram. Quase tudo acontece nas mensagens diretas, e o estoque, os pedidos e os pagamentos eram controlados à mão. No nosso projeto de extensão (GrowMarket) criamos um sistema web para ajudar nisso. Aqui levamos a mesma ideia para o celular, usando Flutter, já que é no celular que a lojista atende as clientes.

O app é todo em Dart, sem servidor. Ele usa o mesmo banco SQLite do sistema web e consulta algumas APIs públicas e gratuitas.

## O que dá para fazer no app

- Entrar com e-mail e senha (administradora ou funcionária).
- Cadastrar produtos e acompanhar o estoque, com busca, filtro e aviso de estoque baixo.
- Cadastrar clientes e abrir a conversa delas no Instagram ou no WhatsApp.
- Montar pedidos (o estoque baixa sozinho), gerar o Pix com QR Code, marcar como pago, cancelar pedidos pendentes e estornar pedidos pagos (só a administradora).
- Cadastrar fornecedores e registrar compras; o CNPJ preenche os dados da empresa.
- Ver relatórios: faturamento líquido, ticket médio, produtos mais e menos vendidos, horário de pico e próximo feriado.
- Usar uma central de mensagens **simulada**: as conversas ficam no banco do app e nada é enviado ao Instagram. A partir da conversa dá para cadastrar a cliente e montar o pedido.

## APIs

| Serviço | Para quê | Chave |
|---|---|---|
| ViaCEP (reserva: BrasilAPI CEP) | Endereço a partir do CEP | não precisa |
| BrasilAPI Feriados | Próximo feriado nos relatórios | não precisa |
| BrasilAPI CNPJ | Dados do fornecedor | não precisa |

Também geramos o Pix (código copia-e-cola e QR Code) dentro do próprio app, sem API, e o frete é calculado por uma tabela de faixas de CEP.

Não usamos a API oficial do Instagram: ela exige conta profissional, aprovação da Meta e um servidor com HTTPS, o que não cabe em um projeto só em Dart.

## Como rodar

Com o Flutter instalado:

1. Baixe o ZIP do GitHub e extraia.
2. O ZIP cria uma pasta dentro de outra (`growmarket_mobile-main` dentro de `growmarket_mobile-main`). Abra no VS Code **a pasta de dentro**, a que mostra `lib`, `web`, `android` e `pubspec.yaml`.
3. No terminal do VS Code, rode `flutter pub get`.
4. Aperte **F5** (ou rode `flutter run -d chrome --web-port 8080`). Se der erro na primeira vez, rode de novo.

Login de demonstração: `admin@lojinhadavits.com` / `admin123`

Para Android, use `flutter run` e escolha o aparelho ou emulador.

## Organização do código

```
assets/growmarket.db   banco do sistema web (dados fictícios)
lib/core/              formatação e tema
lib/data/              banco, modelos e regras de negócio
lib/services/          APIs, frete, Pix e contatos
lib/ui/                telas
```

## Banco de dados

É o mesmo `growmarket.db` do sistema web, com as tabelas, regras e gatilhos originais. O app só acrescenta a coluna `cnpj` em fornecedores e troca a senha do administrador de demonstração para o formato que o app consegue ler. O banco fica apenas no aparelho (ou no navegador), sem sincronização. O DB Browser for SQLite serve para abrir e conferir o arquivo.
