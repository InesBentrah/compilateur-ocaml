{ (* -*- tuareg -*- *)
  open Lexing
  open Error
  open Position
  open HopixParser

  exception UnfinishedString of string
  exception CharacterNotAllowedInAString of (string * char)

  let next_line_and f lexbuf  =
    Lexing.new_line lexbuf;
    f lexbuf

  let error lexbuf =
    error "during lexing" (lex_join lexbuf.lex_start_p lexbuf.lex_curr_p)


}

let newline = ('\010' | '\013' | "\013\010")

let blank   = [' ' '\009' '\012']

let digit = ['0'-'9']
let lower = ['a'-'z']
let upper = ['A'-'Z']

let ident = [lower, upper, digit, '_']*

let something_id = lower indent
let constr_id = upper indent
let type_variable = '`' something_id

let integer = '-'? (digit+ | 0x[digit, 'a'-'f', 'A'-'F']+ | 0b['0','1']+ | 0o['0'-'7']+)


let escaped_char = '\\'(['0'-'1']['0'-'9']{2} | '2'['0'-'4']['0'-'9'] | '2'['5']['0'-'5'])

let atom = ...
let allowed_char = ...

rule token = parse
  (** Layout *)
  | newline         { next_line_and token lexbuf  }
  | blank+          { token lexbuf                }
  | eof             { EOF                         }
  (* Keywords *)
  | "fun"           { FUN                         }
  | "type"          { TYPE                        }
  | "let"           { LET                         }
  | "extern"        { EXTERN                      }
  | "and"           { AND                         }
  | "match"         { MATCH                       }
  | "if"            { IF                          }
  | "then"          { THEN                        }
  | "else"          { ELSE                        }
  | "ref"           { REF                         }
  | "while"         { WHILE                       }
  | "do"            { DO                          }
  | "until"         { UNTIL                       }
  | "for"           { FOR                         }
  | "from"          { FROM                        }
  | "to"            { TO                          }
  (* Symbols *)
  | '!'             { EXCLAM                      }
  | '\\'            { BACKSLASH                   }
  | ":="            { AFFECT                      }
  | ':'             { COLON                       }
  | ';'             { SEMICOLON                   }
  | "->"            { ARROW                       }
  | '('             { LPAREN                      }
  | ')'             { RPAREN                      }
  | ','             { COMMA                       }
  (* Syntax *)
  | integer         { INT (integer)               }
  | '"'             { read_string (Buffer.create 10) lexbuf}
  | something_id    { IDENT (something_id)        }
  | constr_id       { CONSTR_IDENT (constr_id)    }
  (** Lexing error. *)
  | _               { error lexbuf "unexpected character." }
and read_string buf = parse
  (* Reads all charactes until the end of the string and saves them in a buffer *)
  (* Creates a STRING token with the content of the buffer as value *)
  | eof             { raise UnfinishedString (Buffer.contents buf) }
  | '"'             { STRING (Buffer.contents buf) }
  | allowed_char    { Buffer.add_string buf (Lexing.lexeme lexbuf); read_string lexbuf }
  | _ as bad_char   { raise CharacterNotAllowedInAString ((Buffer.contents buf), bad_char) }
