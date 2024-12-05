(** This module implements a bidirectional type checker for Hopix. *)

open HopixAST

(** Error messages *)

let invalid_instantiation pos given expected =
  HopixTypes.type_error pos (
      Printf.sprintf
        "Invalid number of types in instantiation: \
         %d given while %d were expected." given expected
    )

let rec check_equal_types pos ~expected ~given =
  if expected <> given
  then
    HopixTypes.(type_error pos
                  Printf.(sprintf
                            "Type mismatch.\nExpected:\n  %s\nGiven:\n  %s"
                            (string_of_aty expected)
                            (string_of_aty given)))

(** Linearity-checking code for patterns *)

let rec check_pattern_linearity
        : identifier list -> pattern Position.located -> identifier list
  = fun vars Position.{ value; position; } -> match value with
    | PVariable v -> 
      if List.mem v.value vars 
        then HopixTypes.type_error v.position (Printf.sprintf "The variable %s has already appeared in this pattern." (let Id i = v.value in i)) 
        else v.value :: vars
    | PWildcard -> vars
    | PTypeAnnotation (p, t) -> check_pattern_linearity vars p
    | PLiteral _ -> vars
    | POr (pL) -> List.fold_left check_pattern_linearity vars pL
    | PAnd (pL) -> List.fold_left check_pattern_linearity vars pL
    | PTaggedValue (_, _, pL) -> List.fold_left check_pattern_linearity vars pL
    | PRecord (lpL, _) -> List.fold_left (fun vars (_, p) -> check_pattern_linearity vars p) vars lpL
    | PTuple (pL) -> List.fold_left check_pattern_linearity vars pL 

(** Type-checking code *)

let rec check_type_scheme :
      HopixTypes.typing_environment ->
      Position.t ->
      HopixAST.type_scheme ->
      HopixTypes.aty_scheme * HopixTypes.typing_environment
  = fun env pos (ForallTy (ts, ty)) ->
    let tl = List.map Position.value ts in
    let env' = HopixTypes.bind_type_variables pos env tl in
    (Scheme (tl, ty_to_aty ty), env')
    (*Pas certain*)

and ty_to_aty : HopixAST.ty Position.located -> HopixTypes.aty
  = fun ty -> match (Position.value ty) with
  | TyCon(t, tyll) -> ATyCon (t, List.map ty_to_aty tyll)
  | TyArrow(tin, tout) -> ATyArrow(ty_to_aty tin, ty_to_aty tout)
  | TyTuple(tyll) -> HopixTypes.hprod (List.map ty_to_aty tyll)
  | TyVar(tv) -> ATyVar(tv) 

let synth_literal : HopixAST.literal -> HopixTypes.aty =
  fun l -> match l with
    | LInt _ -> HopixTypes.hint
    | LString _ -> HopixTypes.hstring
    | LChar _ -> HopixTypes.hchar

let rec check_pattern :
      HopixTypes.typing_environment ->
      HopixAST.pattern Position.located ->
      HopixTypes.aty ->
      HopixTypes.typing_environment
  = fun env Position.({ value = p; position = pos; } as pat) expected -> 
    let _ = check_pattern_linearity [] pat in match p with
  | PWildcard -> env
  | PVariable v -> HopixTypes.bind_value (Position.value v) (HopixTypes.monomorphic_type_scheme expected) env
  | PTuple pl as x -> 
      let tl = HopixTypes.destruct_product_type pos expected in (* liste des types internes au tuple *)
      List.fold_left2 check_pattern env pl tl (* vérification de typage correcte *)
  | _ as x -> 
      let t, env' = synth_pattern env pat in
      check_equal_types pos expected t;
      env'

and synth_pattern :
      HopixTypes.typing_environment ->
      HopixAST.pattern Position.located ->
      HopixTypes.aty * HopixTypes.typing_environment
  = fun env Position.{ value = p; position = pos; } -> match p with
  | PTypeAnnotation (p, ty) ->
    let ty' = ty_to_aty ty in
    let env' = check_pattern env p ty' in
    (ty', env')

  | PLiteral l -> (synth_literal (Position.value l), env)

  | PTaggedValue(_, None, _) ->
    HopixTypes.type_error pos "Erreur : Pas de type trouvé"

  | PTaggedValue(cons, Some tll, pl) -> 
    let scheme = HopixTypes.lookup_type_scheme_of_constructor (Position.position cons) (Position.value cons) env in
    let type_list = List.map ty_to_aty tll in 
    let aty = HopixTypes.instantiate_type_scheme scheme type_list in
    let tl, out = HopixTypes.destruct_function_type_maximally pos aty in
    let env' = List.fold_left2 check_pattern env pl tl in 
    (out, env')        

  | PRecord (lpl, None) -> 
    HopixTypes.type_error pos "Erreur : Pas de type trouvé"
    
  | PRecord (lpl, Some tll) -> 
    let tll' = List.map (fun t -> HopixTypes.internalize_ty env t) tll in
    
    let label = fst (List.hd lpl) in
    let type_cons, _, labels =
      let (LId _) = label.value in HopixTypes.lookup_type_constructor_of_label label.position label.value env in

    let env =
      List.fold_left(
        fun env (Position.{ position = label_pos; value = label_val }, pat) ->
          let label_scheme = HopixTypes.lookup_type_scheme_of_label label_pos label_val env in
          let inst = HopixTypes.instantiate_type_scheme label_scheme tll' in
          let _, expected = HopixTypes.destruct_function_type label_pos inst in
          
          let given, env = synth_pattern env pat in
          check_equal_types label_pos ~expected ~given;
          env
      ) env lpl
    in ATyCon (type_cons, tll'), env

  | PTuple (pl) -> failwith "TODO A"
  | _ -> failwith "TODO B"
  
let rec synth_expression :
      HopixTypes.typing_environment ->
      HopixAST.expression Position.located ->
      HopixTypes.aty
  = fun env Position.{ value = e; position = pos; } -> match e with
  | Literal l -> synth_literal (Position.value l)

  | Variable(i, None) ->
    let Scheme(_, ty) = HopixTypes.lookup_type_scheme_of_identifier (Position.position i) (Position.value i) env
    in ty

  | Variable (i, Some tll) -> 
    let scheme = HopixTypes.lookup_type_scheme_of_identifier (Position.position i) (Position.value i) env in
    let atyl = List.map ty_to_aty tll in 
    HopixTypes.instantiate_type_scheme scheme atyl

  | Tagged (cons, None, el) -> failwith "No tag hint"
  | Tagged (cons, Some tll, el) -> 
    let scheme = HopixTypes.lookup_type_scheme_of_constructor (Position.position cons) (Position.value cons) env in
    let atyl = List.map ty_to_aty tll in
    let applied = HopixTypes.instantiate_type_scheme scheme atyl in
    (*let tl, out = HopixTypes.destruct_function_type_maximally pos applied in *)
    (* (fun t -> let tin, tout = HopixTypes.destruct_function_type pos t in ) *)
    (*ignore( List.map2 (check_expression env) el tl); out (* Pause problème si "el" n'a pas la bonne taille *) *)
    synth_inner_tagged env el applied

  | Record (_, None) -> HopixTypes.type_error pos "Pas de types triuve."
  
  | Record (lel, Some tL) ->
      let label = fst (List.hd lel) in
      let type_cons, _, _ = 
      try HopixTypes.lookup_type_constructor_of_label label.position label.value env 
      with 
        | HopixTypes.Unbound (pos, Label (LId s)) -> HopixTypes.type_error pos (Printf.sprintf "There is no type definition for label `%s'." s) in

      let tL' = List.map (fun ty -> HopixTypes.internalize_ty env ty) tL in

      List.iter (
        fun (Position.{ position = label_pos; value = label_val }, expr) ->
          let scheme = HopixTypes.lookup_type_scheme_of_label label_pos label_val env in
          let ty = HopixTypes.instantiate_type_scheme scheme tL' in (* problème de taille ou type au niveau de tL'*)
          
          let _, expected = HopixTypes.destruct_function_type label_pos ty in
          let given = synth_expression env expr in
          
          check_equal_types label_pos ~expected ~given
        ) lel;

      ATyCon (type_cons, tL')

  | Field (e, l, _) -> 
    let expression_type = synth_expression env e in
    begin 
      match expression_type with
      | ATyCon (_, tL) ->
          let scheme =
            try HopixTypes.lookup_type_scheme_of_label l.position l.value env
            with
            | HopixTypes.Unbound (pos, Label (LId s)) -> HopixTypes.type_error pos (Printf.sprintf "Unbound label `%s'." s) in

          let ty =
            try HopixTypes.instantiate_type_scheme scheme tL
            with
            | HopixTypes.InvalidInstantiation { expected; given } -> invalid_instantiation (Position.position e) expected given in

          let _, expected = (HopixTypes.destruct_function_type l.position ty) in expected

      | _ as y -> y
    end

  | Tuple [] -> HopixTypes.hunit
  | Tuple el -> ATyTuple (List.map (synth_expression env) el)

  | Sequence [] -> failwith "Should not happen"
  | Sequence el ->
      let revl = List.rev el in
      revl |> List.tl |> List.map (fun e -> check_expression env e HopixTypes.hunit) |> ignore;
      revl |> List.hd |> synth_expression env

  | Define (vdef, e) ->
    let env' = check_value_definition env vdef in
    synth_expression env' e

  | Fun f -> failwith "D'après le sujet les fonctions sont annotées"

  | Apply (e1, e2) ->
    let tfun = synth_expression env e1 in 
    let (tin, tout) = HopixTypes.destruct_function_type pos tfun in
    check_expression env e2 tin; tout

  | Ref e -> synth_expression env e |> HopixTypes.href

  | Assign (e1, e2) ->
    (* On autorise pas le changement de type de e1 *)
    synth_expression env e1 |>
    HopixTypes.destruct_reference_type pos |>
    check_expression env e2;
    HopixTypes.hunit

  | Read e ->
    synth_expression env e |>
    HopixTypes.destruct_reference_type (Position.position e)

  | Case (e, bl) -> 
    let type_e = synth_expression env e in 
    let tl = List.map (synth_branch env type_e) bl in
    let out = List.hd tl in
    List.tl tl |>List.map (fun t -> check_equal_types pos t out) |> fun _ -> ();
    out

  | IfThenElse (cond, e1, e2) ->
    check_expression env cond HopixTypes.hbool;
    let ty = synth_expression env e2 in
    check_expression env e1 ty;
    ty

  | While (cond, body) ->
    check_expression env cond HopixTypes.hbool;
    check_expression env body HopixTypes.hunit;
    HopixTypes.hunit

  | For (ident, start, stop, body) ->
    check_expression env start HopixTypes.hint;
    check_expression env stop HopixTypes.hint;
    let env' = HopixTypes.bind_value (Position.value ident) (Scheme([], HopixTypes.hint)) env in
    check_expression env' body HopixTypes.hunit;
    HopixTypes.hunit

  | TypeAnnotation (e, ty) -> (* Ne peut pas contenir de Forall d'après l'AST *)
    let aty = ty_to_aty ty in (* donc les fonctions anonymes (annotées d'après le sujet) *)
    check_expression env e aty; (* ont des types explicites *)
    aty

and check_expression :
      HopixTypes.typing_environment ->
      HopixAST.expression Position.located ->
      HopixTypes.aty ->
      unit
  = fun env (Position.{ value = e; position = pos; } as exp) expected ->
    match e, expected with
    | Fun (FunctionDefinition(p, e)), ATyArrow(tin, tout) ->
      let env' = check_pattern env p tin in
      check_expression env' e tout;
    | _ ->
      let t = synth_expression env exp in
      check_equal_types pos expected t

and synth_branch :
  HopixTypes.typing_environment ->
  HopixTypes.aty ->
  HopixAST.branch Position.located ->
  HopixTypes.aty
  = fun env type_to_match (Position.{value = Branch(p, e); position = pos}) ->
    let env' = check_pattern env p type_to_match in 
    synth_expression env' e


and check_value_definition :
      HopixTypes.typing_environment ->
      HopixAST.value_definition ->
      HopixTypes.typing_environment
  = fun env def -> match def with
  | SimpleValue(i, None, e) ->
    let tye = (e |> synth_expression env |> HopixTypes.monomorphic_type_scheme) in
    HopixTypes.bind_value (Position.value i) tye env

  | SimpleValue(i, Some ts, e) ->
    (* À changer dans le futur *)
    let (Scheme(_, ty), env') = check_type_scheme env (Position.position ts) (Position.value ts) in
    check_expression env' e ty;
    HopixTypes.bind_value (Position.value i) (HopixTypes.monomorphic_type_scheme ty) env'

  | RecFunctions(fdl) ->
    let env' = List.fold_left
    (fun env (i, Some ts, fundef) -> (* Ajoute à l'env les types annotés aux noms des fonctions *)
      let (scheme, _) = check_type_scheme env (Position.position ts) (Position.value ts) in
      HopixTypes.bind_value (Position.value i) scheme env) env fdl in
      ignore (
        List.map (fun (_, Some ts, fdef) -> is_correct_fundef env' ts fdef) fdl
      );
      env'

and is_correct_fundef :
  HopixTypes.typing_environment ->
  HopixAST.type_scheme Position.located ->
  HopixAST.function_definition ->
  unit
  = fun env ts (FunctionDefinition(p, e)) ->
    let pos, value = (Position.position ts), (Position.value ts) in
    let (Scheme(_, ATyArrow(tin, tout)), env') = check_type_scheme env pos value in
    let env_ = check_pattern env' p tin in
    check_expression env_ e tout

and synth_inner_tagged :
  HopixTypes.typing_environment ->
  HopixAST.expression Position.located list ->
  HopixTypes.aty ->
  HopixTypes.aty
  = fun env ell t -> match ell with
    | [] -> t 
    | el::q -> let tin, tout = HopixTypes.destruct_function_type (Position.position el) t in 
      check_expression env el tin; synth_inner_tagged env q tout


let check_definition env = function
  | DefineValue vdef ->
    begin try
      check_value_definition env vdef
    with (HopixTypes.Unbound(pos, bind)) ->
      HopixTypes.type_error pos Printf.(sprintf "Unbound %s." (HopixTypes.string_of_binding bind)) end

  | DefineType (t, ts, tdef) ->
     let ts = List.map Position.value ts in
     HopixTypes.bind_type_definition (Position.value t) ts tdef env

  | DeclareExtern (x, tys) ->
     let tys, _ = Position.located_pos (check_type_scheme env) tys in
     HopixTypes.bind_value (Position.value x) tys env

let typecheck env program =
  List.fold_left
    (fun env d -> Position.located (check_definition env) d)
    env program

type typing_environment = HopixTypes.typing_environment

let initial_typing_environment = HopixTypes.initial_typing_environment

let print_typing_environment = HopixTypes.string_of_typing_environment
