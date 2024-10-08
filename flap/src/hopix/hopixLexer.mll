{ (* -*- tuareg -*- *)
  open Lexing
  open Error
  open Position
  open HopixParser

  exception UnfinishedString of string
  exception CharacterNotAllowedInAString of (string * char)
  exception UnifinishedComment of string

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
let hex_digit = [digit, 'A'-'F', 'a'-'f']
let ident = [lower, upper, digit, '_']*

let something_id = lower indent
let constr_id = upper indent
let type_variable = '`' something_id

let integer = '-'? (digit+ | "0x" hex_digit+ | 0b['0','1']+ | 0o['0'-'7']+)

let escaped_char = '\\'(['0'-'1']['0'-'9']{2} | '2'['0'-'4']['0'-'9'] | '2'['5']['0'-'5'])
let escaped_hex = "0x" hex_digit{2}
let printable = '\033' | ['\035'-'\038'] | ['\040'-'\125']
let atom = '\\' | '\n' | '\t' | '\b' | '\r' | escaped_hex | escaped_char

let allowed_char = atom | "\'" | '"'
let allowed_c_in_str = atom | '\'' | "\""

let character = '\'' allowed_char '\''

rule token = parse
  (** Layout *)
  | newline         { next_line_and token lexbuf  }
  | blank+          { token lexbuf                }
  | eof             { EOF                         }
  | "{*"            { ignore_comment 0 lexbuf     }
  | "##"            { ignore_line_comment lexbuf  }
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
  (* Binary operators *)
  | '+'             { PLUS                        }
  | '-'             { MINUS                       }
  | '*'             { STAR                        }
  | '/'             { SLASH                       }
  | "&&"            { AND                         }
  | "||"            { OR                          }
  | "=?"            { ISEQUAL                     }
  | "<=?"           { ISLEQ                       }
  | ">=?"           { ISGEQ                       }
  | "<?"            { ISLESS                      }
  | ">?"            { ISGREATER                   }
  (* Symbols *)
  | '='             { EQUAL                       }
  | '!'             { EXCLAM                      }
  | '\\'            { BACKSLASH                   }
  | ":="            { AFFECT                      }
  | ':'             { COLON                       }
  | ';'             { SEMICOLON                   }
  | "->"            { ARROW                       }
  | '('             { LPAREN                      }
  | ')'             { RPAREN                      }
  | ','             { COMMA                       }
  | '<'             { LANGLE                      }
  | '>'             { RANGLE                      }
  | '{'             { LBRACKET                    }
  | '}'             { RBRACKET                    }
  (* Syntax *)
  | integer         { INT (int_of_string integer) }
  | '"'             { read_string (Buffer.create 10) lexbuf}
  | '\'' allowed_char '\'' { CHAR (allowed_char)  }
  | something_id    { IDENT (something_id)        }
  | constr_id       { CONSTR_IDENT (constr_id)    }
  | type_variable   { TYPE_VAR (type_variable)    }
  (** Lexing error. *)
  | _               { error lexbuf "unexpected character." }
and read_string buf = parse
  (* Reads all charactes until the end of the string and saves them in a buffer *)
  (* Creates a STRING token with the content of the buffer as value *)
  | eof             { raise UnfinishedString (Buffer.contents buf) }
  | '"'             { STRING (Buffer.contents buf) }
  | allowed_c_in_str{ Buffer.add_string buf (Lexing.lexeme lexbuf); read_string lexbuf }
  | _ as bad_char   { raise CharacterNotAllowedInAString ((Buffer.contents buf), bad_char) }
and ignore_comment (depth: int) buf = parse
  (* Saves how deep we are in a comment, and continues until we finally get out*)
  | "*}" when depth <> 0 { ignore_comment (depth - 1) lexbuf }
  | "*}"            { token lexbuf }
  | eof             { UnifinishedComment (Buffer.contents buf) }
  | _               { Buffer.add_string buf (Lexing.lexeme lexbuf); ignore_comment depth lexbuf }
and ignore_line_comment = parse
  | newline         { next_line_and token lexbuf }
  | eof             { EOF }
  | _               { ignore_line_comment lexbuf }

