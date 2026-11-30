# Movimenta

Aplicativo Flutter para pequenos negócios acompanharem produtos, preços, validades e movimentações. O APK disponível no GitHub Releases guarda o estoque no aparelho. Ao abrir, toque em **Entrar** para abrir o perfil local ou em **Criar conta** para criar o primeiro perfil. Se precisar recuperar os dados após reinstalar, use **Restaurar backup copiado** na tela de entrada.

## Usar no dia a dia

- **Início** reúne os alertas e as ações rápidas. Toque no avatar para abrir o menu lateral e editar seu perfil.
- **Estoque** e **Loja** mostram os saldos de cada área. Abra um produto para consultar preços, quantidades e validades.
- **Leitor** abre o scanner pelo botão central. **Mais → Operações** reúne entradas, saídas, vendas, compras, pedidos a fornecedores e calculadora. Para movimentar um produto ou adicioná-lo a uma venda, busque pelo nome, categoria ou código.
- **Mais** dá acesso a histórico, inventário, exportação, configurações e backup. A aparência pode ser clara, escura ou seguir o aparelho.

No cadastro, informe o saldo por área. Use **Mover para localização** para distribuir as unidades e **Adicionar validade** para atribuir datas às posições. Na edição, altere a quantidade atual e revise o ajuste antes de confirmar. A data aceita ano de dois ou quatro dígitos. As saídas usam os lotes que vencem primeiro no destino e na localização selecionados. As fotos de preço e validade pedem confirmação. O ditado usa o serviço de reconhecimento de voz disponível no Android.

Para receber alertas do estoque local, abra **Mais → Configurações e backup → Ativar alertas sonoros** e use **Testar notificação**. A entrega segue as permissões e preferências de som do Android. Faça backups em **Mais → Configurações e backup**.

## Importar uma contagem

Em **Estoque → Importar lista de estoque**, cole o texto e revise os saldos. Use um número ou x para unidades, cx para caixas e fr para fardos. Preencha os saldos ausentes, inclusive quando forem zero. Se um produto se repetir, vale a última contagem.

## Leitor e catálogo

Leia o código pela câmera ou digite-o. Se o produto já estiver cadastrado, a leitura abre os detalhes. Se o código for novo, o cadastro consulta o catálogo embarcado de 3.437 códigos. Com internet, pode consultar o [Open Food Facts](https://world.openfoodfacts.org/) e o [Open Beauty Facts](https://world.openbeautyfacts.org/). Você pode conferir e editar a sugestão ou concluir o cadastro manualmente. QR Codes GS1 Digital Link são convertidos no identificador do produto.

A consulta externa envia o código ou o nome buscado e o identificador do aplicativo. Os dados do Open Food Facts são fornecidos sob a [ODbL](https://opendatacommons.org/licenses/odbl/1-0/).

## Mercado compartilhado

Com o Firebase configurado, o cadastro de dono cria um espaço privado para os produtos, preços e lotes do mercado. A consulta por código procura primeiro nesse espaço, depois no catálogo comum e na API. O APK conectado oferece acesso ao mercado compartilhado e mantém o acesso ao estoque deste aparelho pela tela inicial. Consulte [a configuração do Firebase e o roteiro de teste](docs/firebase.md) para ativar o modo conectado.

## Desenvolver e compilar no Android

Configure Flutter, Android SDK e Java 21. O código Dart fica em `lib/`, os testes em `test/` e a configuração de cada plataforma em `android/`, `ios/` e `web/`.

```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run
flutter build apk --release
```

O APK é gerado em `build/app/outputs/flutter-apk/app-release.apk`. A configuração atual usa a chave de desenvolvimento para instalação direta. Para publicar na Play Store, configure uma chave de produção.
