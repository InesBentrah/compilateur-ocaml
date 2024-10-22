{ (* -*- tuareg -*- *)
  open Lexing
  open Error
  open Position
  open HopixParser

  let next_line_and f lexbuf  =
    Lexing.new_line lexbuf;
    f lexbuf

  let error lexbuf =
    error "lexing" (lex_join lexbuf.lex_start_p lexbuf.lex_curr_p)

}

let newline = ('\010' | '\013' | "\013\010")

let blank   = [' ' '\009' '\012']

let digit = ['0'-'9']
let lower = ['a'-'z']
let upper = ['A'-'Z']
let hex_digit = digit | [ 'A'-'F' 'a'-'f' ]
let ident = (lower | upper | digit | '_')*

let something_id = lower ident
let constr_id = upper ident
let type_variable = '`' something_id

let integer = '-'? (digit+ | "0x" hex_digit+ | "0b" ['0' '1']+ | "0o" ['0'-'7']+)

let char_code = (['0'-'1']['0'-'9']['0'-'9'] | '2'['0'-'4']['0'-'9'] | '2'['5']['0'-'5'])
let escaped_hex = "0x" hex_digit hex_digit
let printable = '\033' | ['\035'-'\038'] | ['\040'-'\125'] | ' '
(* mettre les integers dans atom (pour octale et binaire *)
let escaped_char = "\\" | "\n" | "\b" | "\r" | "\t"
let allowed_char = "'" (printable | "\'" | '"') "'"
let allowed_c_in_str = printable | '\''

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
  | "&&"            { LAND                        }
  | "||"            { LOR                         }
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
  | '&'             { AMPERSAND                   } 
  | '|'             { PIPE                        }
  | '['             { LHOOK                       }
  | ']'             { RHOOK                       }
  | '.'             { DOT                         }
  | '_'             { UNDERSCORE                  }
  (* Syntax *)
  | integer as _int { try INT (Int64.of_string _int) with Failure _ -> error lexbuf "Integer literal too large."    }
  | '"'             { read_string (Buffer.create 10) lexbuf }
  (* Si un char est écrit de façon civilisée *)
  | '\'' printable '\'' as _char { CHAR (_char.[1]) }
  (* S'il est en base 10 *)
  | "'\\" char_code '\'' as _char { CHAR (String.sub _char 2 3 |> int_of_string |> Char.chr)}
  (* S'il est en bas 16  *)
  | "'\\" escaped_hex '\'' as _char { CHAR (String.sub _char 2 4 |> int_of_string |> Char.chr)}
  (* S'il est échapé     *)
  | "'\\n'"   { CHAR ('\n')}
  | "\\\\"    { CHAR ('\\')}
  | "'\\r'"   { CHAR ('\r')}
  | "'\\b'"   { CHAR ('\b')}
  | "'\\t'"   { CHAR ('\t')}
  | "'\\''"   { CHAR ('\'')}
  (* la suite *)
  | something_id as _ident { IDENT (_ident)       }
  | constr_id as _constr_id { CONSTR_IDENT (_constr_id) }
  | type_variable as _type_var { TYPE_VAR (_type_var) }
  (** Lexing error. *)
  | _               { error lexbuf "unexpected character." }
and read_string buf = parse
  (* Reads all charactes until the end of the string and saves them in a buffer *)
  (* Creates a STRING token with the content of the buffer as value *)
  | eof             { error lexbuf "Unterminated string." }
  | '"'             { STRING (Buffer.contents buf) }
  | allowed_c_in_str{ Buffer.add_string buf (Lexing.lexeme lexbuf); read_string buf lexbuf }
  | "\\n"           { Buffer.add_string buf "\n"; read_string buf lexbuf}
  | "\\b"           { Buffer.add_string buf "\b"; read_string buf lexbuf}
  | "\\t"           { Buffer.add_string buf "\t"; read_string buf lexbuf}
  | "\\r"           { Buffer.add_string buf "\r"; read_string buf lexbuf}
  | "\\\\"          { Buffer.add_string buf "\\"; read_string buf lexbuf}
  | "\\\""          { Buffer.add_string buf "\""; read_string buf lexbuf}
  | '\\' char_code as _char { String.sub _char 1 3 |> int_of_string |> Char.chr |> String.make 1 |> Buffer.add_string buf; read_string buf lexbuf}
  | '\\' escaped_hex as _char { String.sub _char 1 4 |> int_of_string |> Char.chr |> String.make 1 |> Buffer.add_string buf; read_string buf lexbuf}
  | _               { error lexbuf "character not allowed in a string." }
and ignore_comment depth = parse
  (* Saves how deep we are in a comment, and continues until we finally get out*)
  | "*}"            { if depth = 0 then token lexbuf else ignore_comment (depth - 1) lexbuf }
  (*| "*}"            { token lexbuf }*)
  | "{*"            { ignore_comment (depth + 1) lexbuf }
  | eof             { error lexbuf "comment not closed." }
  | _               { ignore_comment depth lexbuf }
and ignore_line_comment = parse
  | newline         { next_line_and token lexbuf  }
  | eof             { EOF                         }
  | _               { ignore_line_comment lexbuf  }

