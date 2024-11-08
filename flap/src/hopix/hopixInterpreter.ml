open Position
open Error
open HopixAST

(** [error pos msg] reports execution error messages. *)
let error positions msg =
  errorN "execution" positions msg

(** Every expression of Hopix evaluates into a [value].

   The [value] type is not defined here. Instead, it will be defined
   by instantiation of following ['e gvalue] with ['e = environment].
   Why? The value type and the environment type are mutually recursive
   and since we do not want to define them simultaneously, this
   parameterization is a way to describe how the value type will use
   the environment type without an actual definition of this type.

*)
type 'e gvalue =
  | VInt       of Mint.t
  | VChar      of char
  | VString    of string
  | VUnit
  | VTagged    of constructor * 'e gvalue list
  | VTuple     of 'e gvalue list
  | VRecord    of (label * 'e gvalue) list
  | VLocation  of Memory.location
  | VClosure   of 'e * pattern located * expression located
  | VPrimitive of string * ('e gvalue Memory.t -> 'e gvalue -> 'e gvalue)

(** Two values for booleans. *)
let ptrue  = VTagged (KId "True", [])
let pfalse = VTagged (KId "False", [])

(**
    We often need to check that a value has a specific shape.
    To that end, we introduce the following coercions. A
    coercion of type [('a, 'e)] coercion tries to convert an
    Hopix value into a OCaml value of type ['a]. If this conversion
    fails, it returns [None].
*)

type ('a, 'e) coercion = 'e gvalue -> 'a option
let fail = None
let ret x = Some x
let value_as_int      = function VInt x -> ret x | _ -> fail
let value_as_char     = function VChar c -> ret c | _ -> fail
let value_as_string   = function VString s -> ret s | _ -> fail
let value_as_tagged   = function VTagged (k, vs) -> ret (k, vs) | _ -> fail
let value_as_record   = function VRecord fs -> ret fs | _ -> fail
let value_as_location = function VLocation l -> ret l | _ -> fail
let value_as_closure  = function VClosure (e, p, b) -> ret (e, p, b) | _ -> fail
let value_as_primitive = function VPrimitive (p, f) -> ret (p, f) | _ -> fail
let value_as_bool = function
  | VTagged (KId "True", []) -> true
  | VTagged (KId "False", []) -> false
  | _ -> assert false

(**
   It is also very common to have to inject an OCaml value into
   the types of Hopix values. That is the purpose of a wrapper.
 *)
type ('a, 'e) wrapper = 'a -> 'e gvalue
let int_as_value x  = VInt x
let bool_as_value b = if b then ptrue else pfalse

(**

  The flap toplevel needs to print the result of evaluations. This is
   especially useful for debugging and testing purpose. Do not modify
   the code of this function since it is used by the testsuite.

*)
let print_value m v =
  (** To avoid to print large (or infinite) values, we stop at depth 5. *)
  let max_depth = 5 in

  let rec print_value d v =
    if d >= max_depth then "..." else
      match v with
        | VInt x ->
          Mint.to_string x
        | VChar c ->
          "'" ^ Char.escaped c ^ "'"
        | VString s ->
          "\"" ^ String.escaped s ^ "\""
        | VUnit ->
          "()"
        | VLocation a ->
          print_array_value d (Memory.dereference m a)
        | VTagged (KId k, []) ->
          k
        | VTagged (KId k, vs) ->
          k ^ print_tuple d vs
        | VTuple (vs) ->
           print_tuple d vs
        | VRecord fs ->
           "{"
           ^ String.concat ", " (
                 List.map (fun (LId f, v) -> f ^ " = " ^ print_value (d + 1) v
           ) fs) ^ "}"
        | VClosure _ ->
          "<fun>"
        | VPrimitive (s, _) ->
          Printf.sprintf "<primitive: %s>" s
    and print_tuple d vs =
      "(" ^ String.concat ", " (List.map (print_value (d + 1)) vs) ^ ")"
    and print_array_value d block =
      let r = Memory.read block in
      let n = Mint.to_int (Memory.size block) in
      "[ " ^ String.concat ", " (
                 List.(map (fun i -> print_value (d + 1) (r (Mint.of_int i)))
                         (ExtStd.List.range 0 (n - 1))
               )) ^ " ]"
  in
  print_value 0 v

let print_values m vs =
  String.concat "; " (List.map (print_value m) vs)

module Environment : sig
  (** Evaluation environments map identifiers to values. *)
  type t

  (** The empty environment. *)
  val empty : t

  (** [bind env x v] extends [env] with a binding from [x] to [v]. *)
  val bind    : t -> identifier -> t gvalue -> t

  (** [update pos x env v] modifies the binding of [x] in [env] so
      that [x ↦ v] ∈ [env]. *)
  val update  : Position.t -> identifier -> t -> t gvalue -> unit

  (** [lookup pos x env] returns [v] such that [x ↦ v] ∈ env. *)
  val lookup  : Position.t -> identifier -> t -> t gvalue

  (** [UnboundIdentifier (x, pos)] is raised when [update] or
      [lookup] assume that there is a binding for [x] in [env],
      where there is no such binding. *)
  exception UnboundIdentifier of identifier * Position.t

  (** [last env] returns the latest binding in [env] if it exists. *)
  val last    : t -> (identifier * t gvalue * t) option

  (** [print env] returns a human readable representation of [env]. *)
  val print   : t gvalue Memory.t -> t -> string
end = struct

  type t =
    | EEmpty
    | EBind of identifier * t gvalue ref * t

  let empty = EEmpty

  let bind e x v =
    EBind (x, ref v, e)

  exception UnboundIdentifier of identifier * Position.t

  let lookup' pos x =
    let rec aux = function
      | EEmpty -> raise (UnboundIdentifier (x, pos))
      | EBind (y, v, e) ->
        if x = y then v else aux e
    in
    aux

  let lookup pos x e = !(lookup' pos x e)

  let update pos x e v =
    lookup' pos x e := v

  let last = function
    | EBind (x, v, e) -> Some (x, !v, e)
    | EEmpty -> None

  let print_binding m (Id x, v) =
    x ^ " = " ^ print_value m !v

  let print m e =
    let b = Buffer.create 13 in
    let push x v = Buffer.add_string b (print_binding m (x, v)) in
    let rec aux = function
      | EEmpty -> Buffer.contents b
      | EBind (x, v, EEmpty) -> push x v; aux EEmpty
      | EBind (x, v, e) -> push x v; Buffer.add_string b "\n"; aux e
    in
    aux e

end

(**
    We have everything we need now to define [value] as an instantiation
    of ['e gvalue] with ['e = Environment.t], as promised.
*)
type value = Environment.t gvalue

(**
   The following higher-order function lifts a function [f] of type
   ['a -> 'b] as a [name]d Hopix primitive function, that is, an
   OCaml function of type [value -> value].
*)
let primitive name ?(error = fun () -> assert false) coercion wrapper f
: value
= VPrimitive (name, fun x ->
    match coercion x with
      | None -> error ()
      | Some x -> wrapper (f x)
  )

type runtime = {
  memory      : value Memory.t;
  environment : Environment.t;
}

type observable = {
  new_memory      : value Memory.t;
  new_environment : Environment.t;
}

(** [primitives] is an environment that contains the implementation
    of all primitives (+, <, ...). *)
let primitives =
  let intbin name out op =
    let error m v =
      Printf.eprintf
        "Invalid arguments for `%s': %s\n"
        name (print_value m v);
      assert false (* By typing. *)
    in
    VPrimitive (name, fun m -> function
      | VInt x ->
         VPrimitive (name, fun m -> function
         | VInt y -> out (op x y)
         | v -> error m v)
      | v -> error m v)
  in
  let bind_all what l x =
    List.fold_left (fun env (x, v) -> Environment.bind env (Id x) (what x v))
      x l
  in
  (* Define arithmetic binary operators. *)
  let binarith name =
    intbin name (fun x -> VInt x) in
  let binarithops = Mint.(
    [ ("`+`", add); ("`-`", sub); ("`*`", mul); ("`/`", div) ]
  ) in
  (* Define arithmetic comparison operators. *)
  let cmparith name = intbin name bool_as_value in
  let cmparithops =
    [ ("`=?`", ( = ));
      ("`<?`", ( < ));
      ("`>?`", ( > ));
      ("`>=?`", ( >= ));
      ("`<=?`", ( <= )) ]
  in
  let boolbin name out op =
    VPrimitive (name, fun _ x -> VPrimitive (name, fun _ y ->
        out (op (value_as_bool x) (value_as_bool y))))
  in
  let boolarith name = boolbin name (fun x -> if x then ptrue else pfalse) in
  let boolarithops =
    [ ("`||`", ( || )); ("`&&`", ( && )) ]
  in
  let generic_printer =
    VPrimitive ("print", fun m v ->
      output_string stdout (print_value m v);
      flush stdout;
      VUnit
    )
  in
  let print s =
    output_string stdout s;
    flush stdout;
    VUnit
  in
  let print_int =
    VPrimitive  ("print_int", fun _ -> function
      | VInt x -> print (Mint.to_string x)
      | _ -> assert false (* By typing. *)
    )
  in
  let print_string =
    VPrimitive  ("print_string", fun _ -> function
      | VString x -> print x
      | _ -> assert false (* By typing. *)
    )
  in
  let bind' x w env = Environment.bind env (Id x) w in
  Environment.empty
  |> bind_all binarith binarithops
  |> bind_all cmparith cmparithops
  |> bind_all boolarith boolarithops
  |> bind' "print"        generic_printer
  |> bind' "print_int"    print_int
  |> bind' "print_string" print_string
  |> bind' "true"         ptrue
  |> bind' "false"        pfalse
  |> bind' "nothing"      VUnit

let initial_runtime () = {
  memory      = Memory.create (640 * 1024 (* should be enough. -- B.Gates *));
  environment = primitives;
}

let rec evaluate runtime ast =
  try
    let runtime' = List.fold_left definition runtime ast in
    (runtime', extract_observable runtime runtime')
  with Environment.UnboundIdentifier (Id x, pos) ->
    Error.error "interpretation" pos (Printf.sprintf "`%s' is unbound." x)

(** [definition pos runtime d] evaluates the new definition [d]
    into a new runtime [runtime']. In the specification, this
    is the judgment:

                        E, M ⊢ dv ⇒ E', M'

*)
and definition runtime d : runtime= match (value d) with
  | DefineValue(vd) -> vdefinition runtime vd
  | _ -> runtime (* On va pas s'embêter à interpréter des types *)

and vdefinition runtime = function
  | SimpleValue(i,_,e) ->
      let v = expression' runtime.environment runtime.memory e in
      {memory = runtime.memory; environment = Environment.bind runtime.environment (value i) v}
  | RecFunctions fdl ->
    begin
    let dummy i = VPrimitive(i, fun _ x -> x) in
    let rec auxe env = function (* Ajoute tous les binds mutuellement recursifs, même *)
      |  [] -> env   (* s'ils ont pas encore la bonne valeur, pour pas avoir d'erreur *)
      | (Id(i),_,_)::q -> auxe (Environment.bind env (Id(i)) (dummy i)) q
    in let rec aux env mem = function
      | [] -> {memory = mem; environment = env}
      | (i,_,f)::q -> let v = expression' env mem (Position.with_pos Position.dummy (Fun(f))) in
      (aux (Environment.bind env (value i) v) mem q) (* On ajoute les vrais binds 1 par 1 *)
    in aux (auxe runtime.environment (List.map (fun (a,b,c) -> (value a, b, c)) fdl)) runtime.memory fdl end

and expression' environment memory e : value =
  expression (position e) environment memory (value e)

(** [expression pos runtime e] evaluates into a value [v] if

                          E, M ⊢ e ⇓ v, M'

   and E = [runtime.environment], M = [runtime.memory].
*)
and expression _ environment memory = function
  | Literal l ->
    litt (value l)

  | Variable (i, _) ->
    Environment.lookup (position i) (value i) environment

  | Tagged (cons, _, []) -> VTagged(value cons, [])
  | Tagged (cons, _, expL) ->
    let vl = eval_expL environment memory expL in
    VTagged(value cons, vl)

  | Record (labExpL, _) ->
    let (labels, exprs) = List.split labExpL in
    let vl = eval_expL environment memory exprs in
    VRecord(List.combine (List.map value labels) vl)

  | Field (exp, l, _) -> field environment memory exp l

  | Tuple [] -> VUnit
  | Tuple expL ->
    let vl = eval_expL environment memory expL in
    VTuple(vl)

  | Sequence expL ->
    let vl = eval_expL environment memory expL in
    List.nth vl ((List.length vl) - 1) (* garde que la dernière valeur *)

  | Define (v, exp) ->
    let r' = vdefinition {memory = memory; environment = environment} v in
    expression' r'.environment r'.memory exp

  | Fun(FunctionDefinition(p, expr)) ->
    VClosure(environment, p, expr)

  | Apply (exp1, exp2) ->
    let e1 = expression' environment memory exp1 in
    let e2 = expression' environment memory exp2 in
    app (position exp1) e1 e2 environment memory

  | Ref exp -> ref environment memory exp

  | Assign (exp1, exp2) -> 
    let e1 = expression' environment memory exp1 in 
    let e2 = expression' environment memory exp2 in 
    assign (position exp1) e1 e2 environment memory

  | Read exp -> lire environment memory exp

  | Case (exp, bL) -> appCase environment memory exp bL

  | IfThenElse (exp1, exp2, exp3) ->
    let e1 = expression' environment memory exp1 in
    condIf environment memory e1 exp2 exp3

  | While (exp1, exp2) -> condWhile environment memory exp1 exp2

  | For (i, exp1, exp2, exp3) -> 
      let v1 = expression' environment memory exp1 in 
      let v2 = expression' environment memory exp2 in 
      begin match (value_as_int v1, value_as_int v2) with
        | (Some b1, Some b2) -> forloop environment memory (value i) b1 b2 exp3
        | _ -> error [position exp1; position exp2] "need to be integers" end

  | TypeAnnotation (exp, _) -> expression' environment memory exp

and litt =
  function
    | LInt i -> VInt i
    | LChar c -> VChar c
    | LString s -> VString s

and eval_expL env mem el =
  let rec aux e = function
    | [] -> []
    | ex::q -> let v = expression' e mem ex in v::(aux e q)
  in aux env el

and field environment memory exp l =
  let v = expression' environment memory exp in
  match v with
    | VRecord lvL -> List.assoc (value l) lvL
    | _ -> error [position exp] "cannot read field value of non-record object"

and app pos exp1 exp2 environment memory = match exp1 with
  | VPrimitive (_, f) -> f memory exp2
  | VClosure (_, p, exp) -> (* On ajoute les variables définies dans p à l'env *)
    begin match trymatch environment p exp2 with 
      | Some env' -> expression' env' memory exp
      | None -> error [pos] "pattern does not match given expression" end
    | _ -> error [pos] "cannot be applied"

and trymatch env pattern v : Environment.t option = match (value pattern, v) with
  (* Agrandit l'env en parcourant un pattern *)
  | (PVariable i, _) -> Some (Environment.bind env (value i) v)
  | (PWildcard, _) -> Some env
  | (PTypeAnnotation(p, _), _) -> trymatch env p v
  | (PLiteral lit, v) -> trymatchlit env lit v
  | (PTaggedValue(cons,_,pl), VTagged(cons', vl)) when (value cons) = cons'-> trymatchlist env pl vl
  | (PRecord(lpl, _), VRecord(lvl)) ->
    let (labels, patterns) = List.split lpl in 
    let (labels', values) = List.split lvl in 
    begin match (List.map value labels = labels', trymatchlist env patterns values) with 
      | (true, Some env) -> Some env (* Il faut que les listes de labels soient les mêmes *)
      | _ -> None end (* Et que chaque pattern match l'expression associée *)
  | (PTuple l, VTuple l') -> trymatchlist env l l'
  | (POr(p::q),v) -> (* le cas POr([]) est inclus en dessous *) 
    begin match trymatch env p v with 
      | None -> trymatch env (unknown_pos (POr(q))) v (* Si pas de match, on passe au suivant *)
      | Some env' -> Some env' end
  | (PAnd([p]),v) -> trymatch env p v
  | (PAnd(p::q),v) ->
    begin match trymatch env p v with 
      | Some env' -> trymatch env' (unknown_pos (PAnd(q))) v 
      | None -> None end (* Dès que ça ne match pas, on arrête *)
  | _ -> None (* p ne match pas v *)

and trymatchlist env pl vl : Environment.t option = match (pl, vl) with
  (* Agrandit l'env en parcourant une liste *)
  | ([], []) -> Some env
  | (p::q, v::w) -> 
      begin match (trymatch env p v) with 
      | Some env' -> trymatchlist env' q w
      | None -> None end
  | _ -> None (* pl ne match pas vl *)

and trymatchlit env lit v : Environment.t option = match (value lit, v) with
  | (LInt(l1), VInt(l2)) when l1 = l2 -> Some env
  | (LString(l1), VString(l2)) when l1 = l2 -> Some env
  | (LChar(l1), VChar(l2)) when l1 = l2 -> Some env
  | _ -> None (* lit ne match pas v *)

and ref environment memory exp : value =
  let e = expression' environment memory exp in
  VLocation(Memory.allocate memory Mint.one e)

and lire environment memory exp : value =
  let e = expression' environment memory exp in
  match value_as_location e with
    | Some addr -> Memory.read (Memory.dereference memory addr) Mint.zero
    | None -> error [position exp] "ref does not exist" (* erreur ref inexistante *)

and condIf environment memory exp1 exp2 exp3 : value =
  if value_as_bool exp1 then expression' environment memory exp2
  else expression' environment memory exp3

and appCase env mem exp bL : value =
  let v = expression' env mem exp in
  let rec aux bL' = match bL' with
    | [] -> error [position exp] "incomplete match case"
    | b::q ->
      let Branch(p, e) = value b in
      match trymatch env p v with (* On s'arrête à la première branche *)
        | Some env' -> expression' env' mem e (* qui match la valeur *)
        | None -> aux q
  in aux bL

and assign pos v1 v2 env mem : value = match value_as_location v1 with 
  | Some addr -> Memory.write (Memory.dereference mem addr) Mint.zero v2; v1
  | None -> error [pos] "cannot assign to something that is not a location"

and condWhile env mem exp1 exp2 =
  let v1 = expression' env mem exp1 in
  if value_as_bool v1 then begin
    ignore (expression' env mem exp2);
    condWhile env mem exp1 exp2 end
  else VUnit

and forloop env mem i start stop exp3 : value = 
  let rec aux start stop = match (start, stop) with 
    | (n, m) when n > m -> VUnit
    | _ -> let env' = Environment.bind env i (int_as_value start) in 
            ignore (expression' env' mem exp3);
            aux (Int64.add start Mint.one) stop
  in match (start,stop) with
    | (n, m) when n > m -> aux m n
    | _ -> aux start stop

(** This function returns the difference between two runtimes. *)
and extract_observable runtime runtime' =
  let rec substract new_environment env env' =
    if env == env' then new_environment
    else
      match Environment.last env' with
        | None -> assert false (* Absurd. *)
        | Some (x, v, env') ->
          let new_environment = Environment.bind new_environment x v in
          substract new_environment env env'
  in
  {
    new_environment =
      substract Environment.empty runtime.environment runtime'.environment;
    new_memory =
      runtime'.memory
  }

(** This function displays a difference between two runtimes. *)
let print_observable (_ : runtime) observation =
  Environment.print observation.new_memory observation.new_environment
