# InstalAI

**Pediu, instalou.** O InstalAI é a central de softwares da sua empresa. As pessoas pedem e instalam os programas
liberados para elas sem abrir chamado. A TI controla tudo por um painel web: quem pode instalar o quê, as
aprovações, a conformidade das máquinas e as atualizações.

Este repositório traz só o necessário para **instalar**. O código-fonte não é público.

- Site: <https://cybercon.com.br/instalai>
- Teste grátis (15 máquinas, 30 dias): <https://licencas.cybercon.com.br/trial>
- Contato: <https://cybercon.com.br/contato>

## Como funciona

| Parte | Onde roda | Como chega |
|---|---|---|
| **Painel** (web + API das máquinas) | Um servidor Linux com Docker | `instalar.sh` deste repositório |
| **Aplicativo** (Central de Softwares) | Cada computador Windows 10/11 | Instalador gerado com a marca da sua empresa |

## 1. Instalar o painel

**Requisitos**

- Linux x86-64 ou ARM64 com Docker 24+ e Docker Compose v2. Bastam 1 vCPU, 1 GB de RAM e 5 GB de disco.
- Um nome no DNS apontando para o servidor, por exemplo `instalai.suaempresa.com.br`.
- Um certificado HTTPS válido. As máquinas não aceitam certificado autoassinado. O instalador oferece dois caminhos:
  - **Automático (Let's Encrypt):** o domínio precisa ser público e as portas 80 e 443 precisam estar abertas para a internet.
  - **Seu certificado:** `certificado.pem` (com a cadeia) e `chave.pem`, servem para domínio interno.

**Instalação**

```bash
curl -fsSLO https://github.com/sklvegana/instalai/releases/latest/download/instalar.sh
sudo bash instalar.sh
```

O instalador:

1. baixa a imagem do painel para a arquitetura do servidor e confere o SHA256;
2. pergunta o domínio, o nome da empresa e o tipo de certificado;
3. gera as chaves e a senha do administrador e grava tudo em `/opt/instalai/painel.env` (modo 600);
4. sobe o painel em `https://<seu-domínio>/admin`.

Anote a senha que aparece no final, porque ela não é mostrada de novo.

## 2. Ativar o teste grátis

1. Crie sua conta em <https://licencas.cybercon.com.br/trial>.
2. Informe a empresa e **o mesmo domínio do painel**.
3. Copie a chave gerada e cole no painel, em **Licença → Salvar**.

A chave vale para 15 máquinas por 30 dias e confere online se continua válida. Para contratar, fale com a gente pelo
site.

## 3. Instalar o aplicativo nas máquinas

### Primeiro: a chave da TI (uma vez)

Cada empresa tem a sua chave de publicação. O serviço do app só instala pacotes assinados por ela. Assim, nem quem
invadir o painel consegue mandar um programa para as máquinas.

1. No painel, abra **Distribuição → Baixar o app** e clique em **Baixar o Gerador**.
2. No computador da TI, abra o Gerador de Pacote e clique em **Conectar ao painel**.
3. Informe o endereço do painel e entre como administrador.
4. Escolha uma senha. O Gerador cria a chave nesse computador, cifrada com a senha, e envia ao painel só a parte pública.

Guarde a senha num cofre de senhas e faça cópia do arquivo `%USERPROFILE%\.publicacao-appstore\*.chave`.

### Depois: o app

Na mesma tela **Baixar o app**:

1. Personalize o nome, as cores, o logo e os textos. Clique em **Salvar**.
2. Clique em **Baixar pacote (.zip)**. O pacote traz:
   - o instalador;
   - o `instalai.json`, com o endereço do seu painel e as chaves de acesso;
   - um LEIA-ME.
3. Instale nas máquinas, como administrador, com os dois arquivos na mesma pasta:

   ```
   InstalAI-Setup-<versão>.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
   ```

   Serve para GPO, Intune ou script. Se o `instalai.json` estiver em outra pasta, use `/CONFIG=\\servidor\pasta\instalai.json`.

O `instalai.json` contém as chaves de acesso ao painel. Guarde o pacote só em locais da TI. Baixe o pacote **depois**
de criar a chave da TI, porque as máquinas recebem a chave na instalação.

Para criar um pacote (.msi, .exe ou .zip), use o Gerador de Pacote. Ele assina o pacote e envia ao painel. Depois é
só liberar o pacote para os grupos em **Aplicativos**.

## Atualizar

Na mesma pasta, rode o instalador de novo. Ele baixa a versão mais nova e mantém as configurações e os dados:

```bash
cd /opt/instalai && sudo bash instalar.sh
```

Para instalar uma versão específica, use `sudo bash instalar.sh --versao vAAAA.MM.DD` (lista em
[Releases](https://github.com/sklvegana/instalai/releases)).

## Operação

```bash
cd /opt/instalai
sudo docker compose ps                      # situação
sudo docker compose logs -f painel          # registros do painel
sudo docker compose restart painel          # depois de editar o painel.env
```

- **Active Directory:** preencha as linhas `LDAP_*` do `painel.env` (só LDAPS) e rode `sudo docker compose up -d`.
  Também dá para configurar em **Configurações** no painel.
- **Backup:** os dados ficam no volume Docker `instalai_painel-dados`. Guarde também o `painel.env`.

  ```bash
  sudo docker run --rm -v instalai_painel-dados:/d -v "$PWD":/b alpine tar czf /b/painel-dados.tgz -C /d .
  ```
- **Portas 80/443 já ocupadas:** responda outra porta HTTPS na instalação (ex.: 8443) e use seu certificado (opção 2).

## Segurança

- O painel roda sem privilégios, com sistema de arquivos só leitura, e fica atrás de um proxy HTTPS.
- Cada versão publicada traz um `SHA256SUMS`, e o `instalar.sh` recusa download que não confere.
- Para relatar uma falha de segurança, use o [contato](https://cybercon.com.br/contato). Não abra issue pública.

---

© CyberConSec. Uso sujeito à licença contratada ou ao período de teste.
