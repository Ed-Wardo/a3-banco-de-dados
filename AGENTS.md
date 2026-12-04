# A3 de Banco de Dados

- Domínio: modelagem de um serviço de IPTV com catálogo e assinaturas fictícias.
- Banco: PostgreSQL 17. Aplicação: Python 3.13 com Psycopg 3.
- Use Docker Compose para preparar o ambiente de laboratório. Os scripts em `sql/` são a fonte para o esquema, os dados e as regras do banco.
- Ao alterar o modelo, confira `docs/der.puml`, regenere `docs/der.png` e revise o README.
- Ao alterar consultas ou regras de negócio, valide em um projeto Compose isolado com `docker compose up -d --wait` e `docker compose run --rm testes`.
- Use parâmetros para entradas no SQL da aplicação. Preserve os privilégios restritos de `a3_app` e controle a transação na aplicação.
- Use apenas dados fictícios e credenciais de laboratório. Preserve os volumes e os dados existentes ao preparar o ambiente.
- A publicação de commits e tags é feita pelo autor do trabalho. Registre a assistência recebida, as correções e a verificação no README.
