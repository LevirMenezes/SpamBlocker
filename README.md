# Bloqueador de spam para iOS

App em SwiftUI que bloqueia ou identifica chamadas a partir de uma lista sua. Sem servidor e sem dependências de terceiros no app. Compila no GitHub Actions, sem Mac.

## Instalar

1. Crie um repositório no GitHub e envie esta pasta. O `.github` precisa ficar na raiz.
2. Em **Actions > iOS > Run workflow**, rode o build. O `SpamBlocker.ipa` fica em **Artifacts**, dentro de um zip.
3. No Windows, abra o `.ipa` no Sideloadly, conecte o iPhone pelo cabo e instale com o seu Apple ID. Não marque a opção que remove extensões (PlugIns).
4. No iPhone, confie no seu perfil em **Ajustes > Geral > VPN e Gerenciamento de Dispositivo**. Se o iOS pedir, ative o Modo de Desenvolvedor em **Privacidade e Segurança**.
5. Abra o app, vá em **Status > Abrir Ajustes** e ative o Bloqueador.

Com Apple ID grátis, a assinatura vence em 7 dias. Reinstale por cima, com o mesmo Apple ID e sem apagar o app, para manter a lista.

## Primeiro teste

1. Na aba **Status**, "Pasta compartilhada" deve mostrar **OK**. É o ponto mais incerto da conta grátis.
2. Adicione o número de outro telefone seu como **Só identificar**. Ele não pode estar nos seus contatos. Ligue: o rótulo deve aparecer.
3. Troque a regra para **Bloquear** (apague e crie de novo). Ligue: o iPhone não deve tocar.

Se a pasta aparecer como **Indisponível**, preencha `CallDirectory/seed.csv`, gere outro build e reinstale. Nesse modo, a lista só muda com um novo build.

## CSV

```csv
numero;rotulo;acao
11 98765-4321;Banco X;identificar
0303 123 4567;Telemarketing;bloquear
1130000000..1130000099;Central Y;bloquear
```

Só o número é obrigatório. A ação padrão é bloquear. `A..B` é uma faixa de até 10.000 números, e a lista toda vai até 100.000.

## Estrutura

| Pasta | O que tem |
|---|---|
| `Core/` | Números, regras, CSV e arquivos. Sem interface, testável com `swift test --package-path Core`, inclusive no Swift para Windows |
| `App/` | Telas em SwiftUI e o pedido de recarga ao iOS |
| `CallDirectory/` | Extensão que entrega a lista ao iOS |
| `project.yml` | Definição do projeto. O XcodeGen gera o `.xcodeproj` |
| `scripts/package-ipa.sh` | Assinatura ad hoc com os entitlements e empacotamento |

## Limites

- O iOS não avisa o app de cada chamada, então não há histórico de bloqueios.
- A API não aceita prefixo, só números completos.
- Chamadas do WhatsApp e SMS ficam de fora.
- A forma como 0800 e 0303 chegam ao iOS depende da operadora. Confira com uma chamada real.

## Decisão: lista em arquivo no App Group

**Contexto:** a extensão roda em outro processo e com pouca memória.
**Decisão:** o app valida e ordena as regras e grava um arquivo de texto simples. A extensão lê linha a linha e sempre recarrega a lista inteira.
**Consequências:** o código é simples e não há estado incremental para divergir. Cada mudança reenvia tudo, o que é aceitável até o teto de 100.000 números. Esse teto é conservador: a Apple não documenta o limite.
