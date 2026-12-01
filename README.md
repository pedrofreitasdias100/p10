# Clin+

Sistema de gestão de clínica com sete microsserviços de negócio, API Gateway e servidor Eureka. Cada serviço utiliza banco H2 próprio, persistido em volume Docker.

## Tecnologias

- Java 21, Spring Boot 3.3.4 e Spring Cloud 2023.0.3.
- Gradle 8.14.2; o serviço de usuários também possui configuração Maven 3.9.9.
- Spring Security com JWT HS256 e senhas BCrypt.
- Docker Compose, Eureka e Spring Cloud Gateway MVC.

## Execução

Requisitos: Docker Desktop com motor Linux e WSL 2 habilitados no Windows. O Java utilizado pela aplicação está nas imagens Docker.

No PowerShell, a partir da raiz:

```powershell
powershell -ExecutionPolicy Bypass -File .\iniciar.ps1
```

O script cria o `.env` quando necessário, gera a chave JWT e a senha inicial, valida a configuração, compila as imagens e aguarda os healthchecks.

Para execução manual, copiar `.env.example` para `.env`, configurar `JWT_SECRET` e `DEMO_ADMIN_PASSWORD` e executar:

```console
docker compose config --quiet
docker compose --parallel 2 build
docker compose up -d --wait --wait-timeout 300
docker compose ps
```

| Acesso | Endereço |
| --- | --- |
| API Gateway | [localhost:8080](http://localhost:8080) |
| Saúde da Gateway | [GET /actuator/health](http://localhost:8080/actuator/health) |
| Eureka | [localhost:8761](http://localhost:8761) |

As portas 8081–8087 ficam restritas à rede interna do Compose. As portas da Gateway e do Eureka são publicadas em `127.0.0.1`.

## Autenticação

Endpoint: `POST /api/auth/login`.

Corpo: `application/x-www-form-urlencoded`, com os campos `email` e `senha`.

As credenciais iniciais estão nas variáveis `DEMO_ADMIN_EMAIL` e `DEMO_ADMIN_PASSWORD` do `.env`. O token retornado deve ser enviado no cabeçalho `Authorization: Bearer <token>`.

Com `APP_DEMO_ENABLED=true`, o serviço de usuários inicializa os perfis ADMINISTRADOR, USUARIO e COLABORADOR e cria o administrador caso o email ainda não exista. Alterar `DEMO_ADMIN_PASSWORD` não redefine a senha de uma conta existente. A alteração de senha utiliza `PUT /api/usuario/{id}` com autorização de administrador.

Os serviços compartilham `JWT_SECRET`, interpretada como bytes UTF-8, e validam assinatura HS256, emissor `clinica-backend` e validade. O perfil é informado na claim `perfilNome`. A validade padrão é de 60 minutos. Alterar a chave exige recriar os serviços e invalida os tokens anteriores.

O serviço de usuários consulta o status atual da conta ao autenticar suas rotas. Os demais serviços validam o JWT localmente; a inativação de uma conta não revoga imediatamente seus tokens nesses serviços.

## Serviços e rotas

| Módulo | Registro no Eureka | Porta | Rotas |
| --- | --- | --- | --- |
| clinica-eureka-server | — | 8761 | Registro e descoberta |
| clinica-gateway | clinica-gateway | 8080 | Roteamento e auditoria |
| clinica-usuario-service | usuario-service | 8081 | `/api/auth/**`, `/api/usuario/**` |
| clinica-paciente-service | paciente-service | 8082 | `/api/pacientes/**`, `/api/prontuarios/**` |
| clinica-atendimento-service | atendimento-service | 8083 | `/api/agendamentos/**`, `/api/atendimentos/**` |
| clinica-farmacia-service | farmacia-service | 8084 | `/api/medicamentos/**` |
| clinica-auditoria-service | auditoria-service | 8085 | `/api/auditorias/**` |
| clinica-relatorio-service | relatorio-service | 8086 | `/api/relatorios/**` |
| clinica-colaboradores-service | colaboradores-service | 8087 | `/api/colaboradores/**` |

O endpoint `GET /actuator/health` é público e utilizado pelos healthchecks. Os endpoints Actuator habilitados são `health` e `info`.

## Fluxos de negócio

- **Pacientes:** o cadastro cria um prontuário. A inativação do paciente também inativa o prontuário.
- **Atendimento:** o agendamento valida paciente e colaborador pelo Eureka. A recepção consulta o prontuário, cria o atendimento e altera o agendamento para RECEPCIONADO. O encerramento finaliza o atendimento e o agendamento vinculado.
- **Colaboradores:** cadastro profissional separado da autenticação, com vínculo opcional ao usuário. O vínculo é único, mas a existência do usuário não é validada remotamente.
- **Farmácia:** cadastro de medicamentos, entrada e saída de estoque, consulta de estoque baixo e inativação. Movimentações utilizam transação e bloqueio pessimista.
- **Relatórios:** consulta aos serviços pelo Eureka com encaminhamento do JWT. Os tipos disponíveis são pacientes, atendimentos, medicamentos e colaboradores. Os filtros `inicio` e `fim` aplicam-se a pacientes e atendimentos. O total representa quantidade de registros.
- **Auditoria:** a Gateway registra POST, PUT, PATCH e DELETE concluídos nos serviços de negócio. O registro utiliza a identidade do JWT e contém serviço, método, caminho, entidade e ID. Login e operações na própria Auditoria não geram registros recursivos.

### Indisponibilidade da Auditoria

Uma operação de negócio confirmada mantém sua resposta. O cabeçalho `X-Auditoria-Status` informa `registrada` ou `falha`. Falhas também são registradas no log da Gateway. A implementação não utiliza transação distribuída ou fila persistente de reenvio. Chamadas internas diretas não passam pelo filtro de auditoria da Gateway.

### Permissões

| Operação | ADMINISTRADOR | USUARIO | COLABORADOR |
| --- | --- | --- | --- |
| Administrar usuários e colaboradores | Sim | Não | Não |
| Consultar cadastros, agenda, atendimento e estoque | Sim | Sim | Sim |
| Gerenciar pacientes, agendar e recepcionar | Sim | Sim | Não |
| Registrar, editar e encerrar atendimento clínico | Sim | Não | Sim |
| Alterar estoque | Sim | Não | Sim |
| Consultar relatórios e auditorias | Sim | Não | Não |

## Postman

Coleção: `postman/clinica-integrada.postman_collection.json`.

Configurar `adminEmail` e `adminPassword` e executar **Login administrador**. A coleção armazena o token e os IDs retornados, com requisições para o fluxo clínico, estoque, relatórios e auditorias.

## Testes

Testes Java, com JDK 21 no ambiente de desenvolvimento:

```powershell
.\gradlew.bat verificar --no-daemon
```

Em Linux/macOS: `./gradlew verificar --no-daemon`. Cada Dockerfile também executa os testes durante o build.

Testes de integração, com Python 3 e a aplicação ativa:

```console
python scripts/teste_integracao.py
```

O teste utiliza a biblioteca padrão, cria dados de demonstração e grava os resultados em `logs/resultado-integracao.json`.

Teste operacional de persistência e recuperação:

```console
python scripts/teste_operacao.py
```

Esse teste interrompe temporariamente a aplicação, recria os contêineres preservando os volumes e simula a indisponibilidade da Farmácia e da Auditoria. Os resultados ficam em `logs/resultado-operacao.json`.

Os resultados registrados estão em [docs/VALIDACAO.md](docs/VALIDACAO.md).

## Operação e persistência

```console
docker compose logs -f gateway atendimento relatorio auditoria
docker compose restart gateway
docker compose down
```

Os sete volumes H2 persistem após a parada ou recriação dos contêineres. O comando `docker compose down -v` remove os volumes e seus dados.

O `.env` contém credenciais locais e não integra o pacote de distribuição. Para implantação externa, são necessários TLS, gestão de segredos, provisionamento de contas e definição da garantia de entrega dos eventos de auditoria.
