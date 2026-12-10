# Demo local

No PowerShell, a partir de um clone limpo:

```powershell
cd infra/docker
docker compose up -d --build
docker compose ps
curl.exe http://localhost:8000/health
```

A API aplica migrations e popula a biblioteca de exercícios ao iniciar. Para
criar as contas `demo-a@openlift.dev` e `demo-b@openlift.dev` com treinos de
exemplo, informe uma senha fora do repositório. O seed é idempotente.

```powershell
$secure = Read-Host "Senha das contas demo" -AsSecureString
$pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
  $env:DEMO_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
  docker compose run --rm -e DEMO_PASSWORD api python -m app.cli seed-demo
} finally {
  Remove-Item Env:DEMO_PASSWORD -ErrorAction SilentlyContinue
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
}
```

Inicie o app em outro terminal, faça login com uma das contas seed e a senha
informada:

```powershell
cd app
flutter pub get
flutter run -d chrome
```

Para resetar os dados locais e repetir a preparação:

```powershell
docker compose down -v
docker compose up -d --build
```

## Ambiente diferente de development

O Compose usa `development` por padrão. Para `staging` ou `production`, defina
um `JWT_SECRET` aleatório com pelo menos 32 caracteres antes de subir. Guarde o
valor num gerenciador de segredos; não o salve no repositório nem compartilhe
em logs.

```powershell
$env:ENV = "staging"
$secure = Read-Host "JWT_SECRET forte (mínimo 32 caracteres)" -AsSecureString
$pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
  $env:JWT_SECRET = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
  docker compose up -d --build
} finally {
  Remove-Item Env:ENV, Env:JWT_SECRET -ErrorAction SilentlyContinue
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
}
```

O mesmo `ENV` e `JWT_SECRET` são enviados à API e ao worker. Para voltar ao
padrão local, remova as variáveis da sessão com
`Remove-Item Env:ENV, Env:JWT_SECRET`.
