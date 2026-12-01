const assert = require('node:assert/strict');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');

const project = 'demo-movimenta';
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const storeHost = process.env.FIRESTORE_EMULATOR_HOST;
assert(authHost && storeHost);
initializeApp({ projectId: project });
const raiz = 'projects/' + project + '/databases/(default)/documents';
const api = 'http://' + storeHost + '/v1/' + raiz;

async function conta(nome, verificado = true) {
  const email = nome + '@example.test';
  const password = 'senha-local-testes';
  const user = await getAuth().createUser({ email, password, emailVerified: verificado });
  const r = await fetch('http://' + authHost + '/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo', {
    method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({email, password, returnSecureToken: true}),
  });
  assert(r.ok);
  return {...user, email, token: (await r.json()).idToken};
}
function campo(v) {
  if (v === null) return {nullValue: null};
  if (Array.isArray(v)) return {arrayValue: {values: v.map(campo)}};
  if (typeof v === 'object') return {mapValue: {fields: Object.fromEntries(
    Object.entries(v).map(([k, item]) => [k, campo(item)]),
  )}};
  if (typeof v === 'boolean') return {booleanValue: v};
  if (typeof v === 'number') return Number.isInteger(v) ? {integerValue: String(v)} : {doubleValue: v};
  return {stringValue: v};
}
function escrever(doc, valor, opcoes = {}) {
  const campos = Object.fromEntries(Object.entries(valor).map(([k,v]) => [k,campo(v)]));
  const w = {update: {name: raiz + '/' + doc, fields: campos}};
  if (opcoes.parcial) w.updateMask = {fieldPaths: Object.keys(campos)};
  if (opcoes.hora) w.updateTransforms = [{fieldPath: opcoes.hora, setToServerValue: 'REQUEST_TIME'}];
  return w;
}
async function chamar(user, endpoint, status, body) {
  const res = await fetch(api + endpoint, {
    headers: {'Content-Type':'application/json', Authorization:'Bearer '+user.token},
    method: body ? 'POST' : 'GET', body: body && JSON.stringify(body),
  });
  const resposta = await res.json();
  assert.equal(res.status, status, JSON.stringify(resposta));
  return resposta;
}
const gravar = (u, status, ...writes) => chamar(u, ':commit', status, {writes});
const dados = (u, mercadoId, cargo, status) => ({
  nome: 'Teste', telefone: '1133334444', email: u.email, mercadoId, cargo, status,
});
async function principal() {
  const [dono, funcionario, outro, semVerificar] = await Promise.all([
    conta('dono'), conta('funcionario'), conta('outro'), conta('pendente', false),
  ]);
  const codigo = 'MKT-0123456789ABCDEF';
  const donoDoc = 'users/' + dono.uid;
  const mercado = 'mercados/' + dono.uid;
  const convite = 'convites/' + codigo;
  const membro = 'users/' + funcionario.uid;
  const produto = mercado + '/produtos/suco';
  const lote = produto + '/lotes/entrada_0';
  await gravar(dono, 403, escrever(donoDoc, dados(dono, dono.uid, 'dono', 'ativo')));
  await gravar(dono, 200,
    escrever(donoDoc, dados(dono, dono.uid, 'dono', 'ativo')),
    escrever(mercado, {nome:'Teste', endereco:'', emailContato:dono.email, codigoConvite:codigo, criadoPor:dono.uid}, {hora:'criadoEm'}),
    escrever(convite, {mercadoId:dono.uid,nome:'Teste'}));
  await chamar(funcionario, '/' + convite, 200);
  await chamar(funcionario, '/convites', 403);
  await chamar(semVerificar, '/' + convite, 403);
  const pedido = {...dados(funcionario, dono.uid, 'funcionario', 'pendente'), codigoConvite:codigo};
  await gravar(funcionario, 403, escrever(membro, {...pedido, mercadoId:outro.uid}));
  await gravar(funcionario, 200, escrever(membro, pedido));
  await gravar(funcionario, 403, escrever(membro, {status:'ativo',cargo:'gerente'}, {parcial:true}));
  await chamar(funcionario, '/' + mercado, 403);
  await gravar(outro, 403, escrever(membro, {status:'ativo',cargo:'funcionario'}, {parcial:true}));
  await gravar(dono, 200, escrever(membro, {status:'ativo',cargo:'funcionario'}, {parcial:true}));
  await chamar(funcionario, '/' + mercado, 200);
  const ficha = {nome:'Suco',categoria:'Bebidas',unidade:'un',preco:7.4,codigoBarras:'',corredorId:'',quantidade:4,naLoja:true,adicionadoPor:dono.uid};
  const posicao = {quantidade:4,destino:'loja',validade:null,local:'Geladeira',adicionadoPor:dono.uid};
  await gravar(funcionario, 403, escrever(produto, ficha, {hora:'atualizadoEm'}));
  await gravar(dono, 403, escrever(lote, posicao, {hora:'atualizadoEm'}));
  await gravar(dono, 200, escrever(produto, ficha, {hora:'atualizadoEm'}),
    escrever(lote, posicao, {hora:'atualizadoEm'}),
    escrever(mercado + '/entradas/entrada', {produtoId:'suco',uid:dono.uid}, {hora:'criadoEm'}));
  const local = mercado + '/localizacoes/loja_Geladeira';
  await gravar(funcionario, 403, escrever(local, {nome:'Geladeira',destino:'loja'}));
  await gravar(dono, 200, escrever(local, {nome:'Geladeira',destino:'loja'}));
  await gravar(dono, 200, escrever(local, {nome:'Geladeira',destino:'loja'}));
  await chamar(outro, '/' + local, 403);
  assert.equal((await chamar(funcionario, '/' + produto, 200)).fields.quantidade.integerValue,'4');
  await chamar(outro, '/' + produto, 403);
  await gravar(funcionario, 403, escrever(lote, {quantidade: 99}, {parcial:true,hora:'atualizadoEm'}));
  await gravar(dono, 200,
    escrever(produto, {quantidade:3}, {parcial:true,hora:'atualizadoEm'}),
    escrever(lote, {quantidade:3}, {parcial:true,hora:'atualizadoEm'}),
    escrever(produto + '/ajustes/um', {uid:dono.uid,responsavel:'Teste',destino:'loja',anterior:4,novo:3,delta:-1,loteId:'entrada_0'}, {hora:'data'}));
  assert.equal((await chamar(funcionario, '/' + lote, 200)).fields.quantidade.integerValue,'3');
  const gestao = mercado + '/gestao/estoque';
  const fichaGestao = mercado + '/fichasGestao/suco';
  const fornecedor = mercado + '/fornecedores/distribuidora';
  const movimento = mercado + '/movimentos/saida';
  const revisao = {versao:'um', localizacoes:{loja:['Geladeira'], estoque:[]}};
  await gravar(funcionario, 403, escrever(gestao, revisao));
  await gravar(dono, 200,
    escrever(gestao, revisao),
    escrever(fichaGestao, {custo:4, minimo:2}),
    escrever(fornecedor, {id:'distribuidora', nome:'Distribuidora', telefone:'11999999999'}),
    escrever(movimento, {uid:dono.uid,dados:{id:'saida',produtoId:'suco',delta:-1}}),
    escrever(produto, {quantidade:2}, {parcial:true,hora:'atualizadoEm'}),
    escrever(lote, {quantidade:2}, {parcial:true,hora:'atualizadoEm'}));
  for (const doc of [gestao, fichaGestao, fornecedor, movimento]) {
    await chamar(funcionario, '/' + doc, 403);
    await chamar(outro, '/' + doc, 403);
    await chamar(dono, '/' + doc, 200);
  }
  assert.equal((await chamar(funcionario, '/' + lote, 200)).fields.quantidade.integerValue,'2');
  await gravar(funcionario, 403, {delete: raiz + '/' + produto});
  await gravar(dono, 200, escrever(gestao, {...revisao,versao:'dois'}),
    {delete: raiz + '/' + produto}, {delete: raiz + '/' + lote});
  const gerente = await conta('gerente');
  const gerenteDoc = 'users/' + gerente.uid;
  await gravar(gerente, 200, escrever(gerenteDoc, {
    ...dados(gerente, dono.uid, 'funcionario', 'pendente'), codigoConvite:codigo,
  }));
  await gravar(dono, 200, escrever(gerenteDoc, {status:'ativo',cargo:'gerente'}, {parcial:true}));
  const projecao = mercado + '/consultaEstoque/acucar';
  const despensa = mercado + '/produtos/acucar';
  const loteEstoque = despensa + '/lotes/privado';
  await gravar(dono, 200,
    escrever(despensa, {...ficha, nome:'Açúcar', naLoja:false}, {hora:'atualizadoEm'}),
    escrever(loteEstoque, {...posicao, destino:'estoque'}, {hora:'atualizadoEm'}));
  await gravar(dono, 200, escrever(projecao, {nome:'Açúcar',validades:['2027-01-15']}));
  const publico = await chamar(funcionario, '/' + projecao, 200);
  assert.deepEqual(Object.keys(publico.fields).sort(), ['nome','validades']);
  await chamar(funcionario, '/' + despensa, 403);
  await chamar(funcionario, '/' + loteEstoque, 403);
  await gravar(funcionario, 403, escrever(projecao, {nome:'Outro',valididades:[]}));

  const item = mercado + '/produtos/leite';
  const caderno = mercado + '/atividades/';
  const entradaLoja = item + '/lotes/entradaLoja';
  const a = (u,tipo,alvo) => ({
    uid:u.uid,nome:'Teste',cargo:u.uid === gerente.uid ? 'gerente' : 'funcionario',
    tipo,alvo,detalhe:'Alteração de teste',
  });
  const itemNovo = {...ficha, nome:'Leite', quantidade:4, adicionadoPor:funcionario.uid, atividadeId:'entradaLoja'};
  const loteNovo = {...posicao, local:null, corredorId:'', adicionadoPor:funcionario.uid, atividadeId:'entradaLoja'};
  await gravar(funcionario, 403, escrever(item, itemNovo, {hora:'atualizadoEm'}));
  await gravar(funcionario, 403,
    escrever(item, itemNovo, {hora:'atualizadoEm'}),
    escrever(entradaLoja, {...loteNovo, destino:'estoque'}, {hora:'atualizadoEm'}),
    escrever(caderno+'entradaLoja', a(funcionario,'produtoLoja','leite'), {hora:'data'}));
  await gravar(funcionario, 200,
    escrever(item, itemNovo, {hora:'atualizadoEm'}),
    escrever(entradaLoja, loteNovo, {hora:'atualizadoEm'}),
    escrever(caderno+'entradaLoja', a(funcionario,'produtoLoja','leite'), {hora:'data'}));
  await gravar(funcionario, 403, escrever(item,{preco:8},{parcial:true,hora:'atualizadoEm'}));
  await gravar(funcionario, 200,
    escrever(item,{preco:8,atividadeId:'novoPreco'},{parcial:true,hora:'atualizadoEm'}),
    escrever(caderno+'novoPreco',a(funcionario,'precoLoja','leite'),{hora:'data'}));
  const validade = escrever(entradaLoja,{validade:null,atividadeId:'novaValidade'},{parcial:true,hora:'atualizadoEm'});
  validade.update.fields.validade = {timestampValue:'2027-01-15T00:00:00Z'};
  await gravar(funcionario, 200,
    validade,
    escrever(item,{atividadeId:'novaValidade'},{parcial:true,hora:'atualizadoEm'}),
    escrever(caderno+'novaValidade',{...a(funcionario,'validadeLoja','leite'),loteId:'entradaLoja'},{hora:'data'}));
  const corredor = mercado + '/corredores/um';
  const atribuicao = {nome:'Corredor 1',funcionarioResponsavelId:funcionario.uid,funcionarioResponsavelNome:'Teste'};
  await gravar(funcionario, 403, escrever(corredor, atribuicao));
  await gravar(gerente, 200,
    escrever(corredor, atribuicao),
    escrever(caderno+'atribuicao',a(gerente,'corredor','um'),{hora:'data'}));
  await chamar(dono, '/' + caderno+'atribuicao', 200);
  await chamar(gerente, '/' + caderno+'novoPreco', 200);
  await chamar(gerente, '/' + caderno+'atribuicao', 403);
  await chamar(funcionario, '/' + caderno+'novoPreco', 403);
  await chamar(outro, '/' + caderno+'novoPreco', 403);

  console.log('Spark: convite, aprovação, isolamento, entrada e ajuste verificados.');
}
principal().catch(erro => {console.error(erro);process.exitCode=1;});
