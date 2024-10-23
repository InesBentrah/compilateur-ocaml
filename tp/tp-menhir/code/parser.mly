%{ (* Emacs, open this with -*- tuareg -*- *)
open AST
%}

%token<int> INT
%token<string> ID
%token PLUS EOF STAR

%start<AST.exp> phrase

%left PLUS STAR

%%

phrase: e=exp EOF
{
  e
}

exp: x=INT
{
  LInt x
}
| x=ID
{
  Id x
}
| e1=exp PLUS e2=exp
{
  Add (e1, e2)
}

| e1=exp STAR e2=exp
{
  Mul (e1, e2)
}
