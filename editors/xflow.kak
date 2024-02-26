hook global BufCreate .*\.xfl %[
    set-option buffer filetype xflow
]

hook global WinSetOption filetype=(xflow) %{
    require-module html
    require-module prolog

    hook window ModeChange pop:insert:.* -group "xflow-trim-indent"  html-trim-indent
    hook window InsertChar '>' -group "xflow-indent" html-indent-on-greater-than
    hook window InsertChar \n -group "xflow-indent" html-indent-on-new-line

    hook -once -always window WinSetOption "filetype=.*" "
        remove-hooks window ""xflow-.+""
    "
}

hook -group xflow-highlight global WinSetOption filetype=(xflow) %{
    add-highlighter "window/xflow" ref xflow
    hook -once -always window WinSetOption "filetype=.*" "
        remove-highlighter ""window/xflow""
    "
}

add-highlighter shared/xflow regions
add-highlighter shared/xflow/comment region //     '$'                    fill comment
add-highlighter shared/xflow/script  default-region				          ref prolog
add-highlighter shared/xflow/tag     region <          >                  regions

add-highlighter shared/xflow/block region \{((#|:|/)\w+)? \} regions
add-highlighter shared/xflow/block/ default-region fill meta
add-highlighter shared/xflow/block/inner region -recurse \{ \{((#|:|/)\w+)?\K (?=\}) ref javascript

add-highlighter shared/xflow/tag/base default-region ref html/tag
add-highlighter shared/xflow/tag/inner region \[         \]	    ref prolog
add-highlighter shared/xflow/tag/block region -recurse \{ \{ \} ref xflow/block
