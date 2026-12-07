# src/ui/widgets/treeview_widget.zsh — TreeViewWidget: hierarchical tree.
emulate -L zsh
setopt localoptions

# TreeViewWidget_constructor <id> [key=value ...] [label ...]
# Props: nodes (newline-separated lines "depth|expanded|label"; positional
# args become depth-0 nodes), cursor (position in the visible list),
# offset (first visible row), new_node_label (label used by the `a` key,
# default "new"), rename_label (label used by the `r` key; empty = no-op),
# error. Extends BaseWidget. Result: select:<label> on Enter, cancel on ESC.
# Editing keys: a add child, d remove node+descendants, r rename,
# n nest (indent under previous sibling), u unnest, e/c expand/collapse,
# right/left expand/collapse-or-move, +/- expand/collapse.
TreeViewWidget_constructor() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  BaseWidget_constructor $id "$@"
  local nodes=$(zobj_get $id nodes)
  if [[ -z $nodes && ${#ZTUI_WIDGET_REST} -gt 0 ]]; then
    local -a built
    local label
    for label in $ZTUI_WIDGET_REST; do built+=("0|1|$label"); done
    nodes=${(F)built}
  fi
  zobj_set $id nodes "$nodes"
  zobj_set $id cursor 0
  zobj_set $id offset 0
  local nnl=$(zobj_get $id new_node_label)
  [[ -z $nnl ]] && zobj_set $id new_node_label "new"
  zobj_set $id error ""
  ZOBJ_RESULT=none
  return 0
}

# _ztui_tree_nodes <id> — fills global array ZTUI_TREE_NODES with the raw
# "depth|expanded|label" lines.
typeset -ga ZTUI_TREE_NODES
# Visible rows: parallel global arrays ZTUI_TREE_VIS_IDX (1-based node line),
# ZTUI_TREE_VIS_DEPTH, ZTUI_TREE_VIS_LABEL, ZTUI_TREE_VIS_EXPANDED,
# ZTUI_TREE_VIS_HAS_CHILD.
typeset -ga ZTUI_TREE_VIS_IDX ZTUI_TREE_VIS_DEPTH ZTUI_TREE_VIS_LABEL ZTUI_TREE_VIS_EXPANDED ZTUI_TREE_VIS_HAS_CHILD

_ztui_tree_nodes() {
  emulate -L zsh
  setopt localoptions
  ZTUI_TREE_NODES=(${(f)"$(zobj_get $1 nodes)"})
  return 0
}

_ztui_tree_set_nodes() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  shift
  zobj_set $id nodes "${(F)@}"
  return 0
}

# _ztui_tree_visible <id> — computes the visible rows (children of collapsed
# nodes are hidden).
_ztui_tree_visible() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  _ztui_tree_nodes $id
  ZTUI_TREE_VIS_IDX=()
  ZTUI_TREE_VIS_DEPTH=()
  ZTUI_TREE_VIS_LABEL=()
  ZTUI_TREE_VIS_EXPANDED=()
  ZTUI_TREE_VIS_HAS_CHILD=()
  integer i n=${#ZTUI_TREE_NODES}
  local -a parts
  integer depth expanded hidden_below=-1
  for (( i = 1; i <= n; i++ )); do
    ztui_widget_split_bar "${ZTUI_TREE_NODES[$i]}"
    parts=("${ZTUI_WIDGET_SPLIT[@]}")
    depth=$parts[1]
    expanded=$parts[2]
    if (( hidden_below >= 0 && depth > hidden_below )); then
      continue
    fi
    hidden_below=-1
    if [[ $expanded == 0 ]]; then
      hidden_below=$depth
    fi
    ZTUI_TREE_VIS_IDX+=($i)
    ZTUI_TREE_VIS_DEPTH+=($depth)
    ZTUI_TREE_VIS_LABEL+=(${parts[3]})
    ZTUI_TREE_VIS_EXPANDED+=($expanded)
    integer has_child=0
    if (( i < n )); then
      local -a nparts
      ztui_widget_split_bar "${ZTUI_TREE_NODES[$(( i + 1 ))]}"
      nparts=("${ZTUI_WIDGET_SPLIT[@]}")
      (( nparts[1] > depth )) && has_child=1
    fi
    ZTUI_TREE_VIS_HAS_CHILD+=($has_child)
  done
  return 0
}

# _ztui_tree_subtree_end <id> <node_idx> — prints the last node-line index
# belonging to the subtree rooted at node_idx (node itself + descendants).
_ztui_tree_subtree_end() {
  emulate -L zsh
  setopt localoptions
  local id=$1 start=$2
  _ztui_tree_nodes $id
  local -a parts
  ztui_widget_split_bar "${ZTUI_TREE_NODES[$start]}"
  parts=("${ZTUI_WIDGET_SPLIT[@]}")
  integer depth=$parts[1] i end=$start
  for (( i = start + 1; i <= ${#ZTUI_TREE_NODES}; i++ )); do
    ztui_widget_split_bar "${ZTUI_TREE_NODES[$i]}"
    parts=("${ZTUI_WIDGET_SPLIT[@]}")
    (( parts[1] <= depth )) && break
    end=$i
  done
  print -r -- $end
  return 0
}

# TreeViewWidget_add <id> <label> — adds a child of the cursor node (after
# its subtree) and expands the parent. With no cursor, appends a root node.
TreeViewWidget_add() {
  emulate -L zsh
  setopt localoptions
  local id=$1 label=$2
  [[ -z $label ]] && label=$(zobj_get $id new_node_label)
  _ztui_tree_visible $id
  integer cursor
  cursor=$(zobj_get $id cursor)
  if (( ${#ZTUI_TREE_VIS_IDX} == 0 )); then
    zobj_set $id nodes "0|1|$label"
    zobj_set $id cursor 0
    return 0
  fi
  integer node_idx=$ZTUI_TREE_VIS_IDX[$(( cursor + 1 ))]
  integer depth=$ZTUI_TREE_VIS_DEPTH[$(( cursor + 1 ))]
  integer end=$(_ztui_tree_subtree_end $id $node_idx)
  _ztui_tree_nodes $id
  local -a parts
  ztui_widget_split_bar "${ZTUI_TREE_NODES[$node_idx]}"
  parts=("${ZTUI_WIDGET_SPLIT[@]}")
  parts[2]=1
  ZTUI_TREE_NODES[$node_idx]="${(j:|:)parts}"
  local -a out
  integer i
  for (( i = 1; i <= end; i++ )); do out+=($ZTUI_TREE_NODES[$i]); done
  out+=("$(( depth + 1 ))|1|$label")
  for (( i = end + 1; i <= ${#ZTUI_TREE_NODES}; i++ )); do out+=($ZTUI_TREE_NODES[$i]); done
  _ztui_tree_set_nodes $id "${out[@]}"
  return 0
}

# TreeViewWidget_remove <id> — removes the cursor node and its descendants.
TreeViewWidget_remove() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  _ztui_tree_visible $id
  (( ${#ZTUI_TREE_VIS_IDX} == 0 )) && return 0
  integer cursor
  cursor=$(zobj_get $id cursor)
  integer node_idx=$ZTUI_TREE_VIS_IDX[$(( cursor + 1 ))]
  integer end=$(_ztui_tree_subtree_end $id $node_idx)
  _ztui_tree_nodes $id
  local -a out
  integer i
  for (( i = 1; i < node_idx; i++ )); do out+=($ZTUI_TREE_NODES[$i]); done
  for (( i = end + 1; i <= ${#ZTUI_TREE_NODES}; i++ )); do out+=($ZTUI_TREE_NODES[$i]); done
  _ztui_tree_set_nodes $id "${out[@]}"
  _ztui_tree_visible $id
  (( cursor >= ${#ZTUI_TREE_VIS_IDX} )) && cursor=$(( ${#ZTUI_TREE_VIS_IDX} - 1 ))
  (( cursor < 0 )) && cursor=0
  zobj_set $id cursor $cursor
  return 0
}

# TreeViewWidget_rename <id> <newlabel> — renames the cursor node.
TreeViewWidget_rename() {
  emulate -L zsh
  setopt localoptions
  local id=$1 newlabel=$2
  [[ -z $newlabel ]] && return 1
  _ztui_tree_visible $id
  (( ${#ZTUI_TREE_VIS_IDX} == 0 )) && return 1
  integer cursor node_idx
  cursor=$(zobj_get $id cursor)
  node_idx=$ZTUI_TREE_VIS_IDX[$(( cursor + 1 ))]
  _ztui_tree_nodes $id
  local -a parts
  ztui_widget_split_bar "${ZTUI_TREE_NODES[$node_idx]}"
  parts=("${ZTUI_WIDGET_SPLIT[@]}")
  parts[3]=$newlabel
  ZTUI_TREE_NODES[$node_idx]="${(j:|:)parts}"
  _ztui_tree_set_nodes $id "${ZTUI_TREE_NODES[@]}"
  return 0
}

# TreeViewWidget_nest <id> — indents the cursor node under its previous
# visible sibling (no-op for the first visible node).
TreeViewWidget_nest() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  _ztui_tree_visible $id
  integer cursor
  cursor=$(zobj_get $id cursor)
  (( cursor == 0 )) && return 0
  integer node_idx=$ZTUI_TREE_VIS_IDX[$(( cursor + 1 ))]
  integer prev_depth=$ZTUI_TREE_VIS_DEPTH[$cursor]
  integer depth=$ZTUI_TREE_VIS_DEPTH[$(( cursor + 1 ))]
  (( depth > prev_depth )) && return 0
  _ztui_tree_nodes $id
  local -a parts
  ztui_widget_split_bar "${ZTUI_TREE_NODES[$node_idx]}"
  parts=("${ZTUI_WIDGET_SPLIT[@]}")
  parts[1]=$(( depth + 1 ))
  ZTUI_TREE_NODES[$node_idx]="${(j:|:)parts}"
  _ztui_tree_set_nodes $id "${ZTUI_TREE_NODES[@]}"
  return 0
}

# TreeViewWidget_unnest <id> — outdents the cursor node by one level.
TreeViewWidget_unnest() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  _ztui_tree_visible $id
  (( ${#ZTUI_TREE_VIS_IDX} == 0 )) && return 0
  integer cursor node_idx depth
  cursor=$(zobj_get $id cursor)
  node_idx=$ZTUI_TREE_VIS_IDX[$(( cursor + 1 ))]
  depth=$ZTUI_TREE_VIS_DEPTH[$(( cursor + 1 ))]
  (( depth == 0 )) && return 0
  _ztui_tree_nodes $id
  local -a parts
  ztui_widget_split_bar "${ZTUI_TREE_NODES[$node_idx]}"
  parts=("${ZTUI_WIDGET_SPLIT[@]}")
  parts[1]=$(( depth - 1 ))
  ZTUI_TREE_NODES[$node_idx]="${(j:|:)parts}"
  _ztui_tree_set_nodes $id "${ZTUI_TREE_NODES[@]}"
  return 0
}

# _ztui_tree_set_expanded <id> <0|1> — sets expanded on the cursor node.
_ztui_tree_set_expanded() {
  emulate -L zsh
  setopt localoptions
  local id=$1 want=$2
  _ztui_tree_visible $id
  (( ${#ZTUI_TREE_VIS_IDX} == 0 )) && return 0
  integer cursor node_idx
  cursor=$(zobj_get $id cursor)
  node_idx=$ZTUI_TREE_VIS_IDX[$(( cursor + 1 ))]
  _ztui_tree_nodes $id
  local -a parts
  ztui_widget_split_bar "${ZTUI_TREE_NODES[$node_idx]}"
  parts=("${ZTUI_WIDGET_SPLIT[@]}")
  parts[2]=$want
  ZTUI_TREE_NODES[$node_idx]="${(j:|:)parts}"
  _ztui_tree_set_nodes $id "${ZTUI_TREE_NODES[@]}"
  return 0
}

TreeViewWidget_measure() {
  emulate -L zsh
  setopt localoptions
  local id=$1
  _ztui_tree_visible $id
  integer longest=0 w h
  integer i
  for (( i = 1; i <= ${#ZTUI_TREE_VIS_LABEL}; i++ )); do
    integer len=$(( ${#ZTUI_TREE_VIS_LABEL[$i]} + ZTUI_TREE_VIS_DEPTH[$i] * 2 + 4 ))
    (( len > longest )) && longest=$len
  done
  integer cols lines_avail
  cols=$(ztui_widget_cols)
  lines_avail=$(ztui_widget_lines)
  w=$(( longest + 4 ))
  (( w < 24 )) && w=24
  (( w > cols - 4 )) && w=$(( cols - 4 ))
  h=$(( ${#ZTUI_TREE_VIS_IDX} + 4 ))
  (( h > lines_avail - 2 )) && h=$(( lines_avail - 2 ))
  (( h < 5 )) && h=5
  zobj_set $id w $w
  zobj_set $id h $h
  return 0
}

TreeViewWidget_layout() {
  emulate -L zsh
  setopt localoptions
  BaseWidget_layout $1
  return 0
}

TreeViewWidget_render() {
  emulate -L zsh
  setopt localoptions
  local id=$1 win=$2
  BaseWidget_render $id $win
  integer x y w h cursor offset
  x=$(zobj_get $id x); y=$(zobj_get $id y)
  w=$(zobj_get $id w); h=$(zobj_get $id h)
  cursor=$(zobj_get $id cursor)
  offset=$(zobj_get $id offset)
  _ztui_tree_visible $id
  integer visible_rows=$(( h - 3 )) i vpos
  (( visible_rows < 1 )) && visible_rows=1
  (( cursor < offset )) && { offset=$cursor; zobj_set $id offset $offset; }
  (( cursor >= offset + visible_rows )) && { offset=$(( cursor - visible_rows + 1 )); zobj_set $id offset $offset; }
  (( offset < 0 )) && offset=0
  for (( vpos = offset + 1; vpos <= ${#ZTUI_TREE_VIS_IDX} && vpos <= offset + visible_rows; vpos++ )); do
    local indent="" marker="  "
    integer d
    for (( d = 1; d <= ZTUI_TREE_VIS_DEPTH[$vpos]; d++ )); do indent+="  "; done
    if (( ZTUI_TREE_VIS_HAS_CHILD[$vpos] == 1 )); then
      if (( ZTUI_TREE_VIS_EXPANDED[$vpos] == 1 )); then marker="- "; else marker="+ "; fi
    fi
    if (( vpos - 1 == cursor )); then
      ztui_widget_role $win selected
    else
      ztui_widget_role $win text
    fi
    ztui_widget_text $win $(( y + vpos - offset )) $(( x + 2 )) "$indent$marker${ZTUI_TREE_VIS_LABEL[$vpos]}"
  done
  ztui_widget_role $win window
  return 0
}

# TreeViewWidget_handle_key <id> <key>
# up/down move; right/+ expand (or move into first child); left/- collapse
# (or move to parent); enter selects the node label; a/d/r/n/u/e/c edit
# the tree as documented above; esc cancels.
TreeViewWidget_handle_key() {
  emulate -L zsh
  setopt localoptions
  local id=$1 key=$2
  _ztui_tree_visible $id
  integer cursor n
  cursor=$(zobj_get $id cursor)
  n=${#ZTUI_TREE_VIS_IDX}
  case $key in
    up|k)
      (( n > 0 && cursor > 0 )) && (( cursor-- ))
      zobj_set $id cursor $cursor
      ZOBJ_RESULT=none
      ;;
    down|j)
      (( n > 0 && cursor < n - 1 )) && (( cursor++ ))
      zobj_set $id cursor $cursor
      ZOBJ_RESULT=none
      ;;
    home) zobj_set $id cursor 0; ZOBJ_RESULT=none ;;
    end)  (( n > 0 )) && zobj_set $id cursor $(( n - 1 )); ZOBJ_RESULT=none ;;
    right|"+"|e)
      if (( n > 0 )) && (( ZTUI_TREE_VIS_HAS_CHILD[$(( cursor + 1 ))] == 1 )); then
        if (( ZTUI_TREE_VIS_EXPANDED[$(( cursor + 1 ))] == 0 )); then
          _ztui_tree_set_expanded $id 1
        else
          (( cursor < n - 1 )) && (( cursor++ ))
          zobj_set $id cursor $cursor
        fi
      fi
      ZOBJ_RESULT=none
      ;;
    left|"-"|c)
      if (( n > 0 )); then
        if (( ZTUI_TREE_VIS_HAS_CHILD[$(( cursor + 1 ))] == 1 )) && (( ZTUI_TREE_VIS_EXPANDED[$(( cursor + 1 ))] == 1 )); then
          _ztui_tree_set_expanded $id 0
        elif (( ZTUI_TREE_VIS_DEPTH[$(( cursor + 1 ))] > 0 )); then
          integer target_depth=$(( ZTUI_TREE_VIS_DEPTH[$(( cursor + 1 ))] - 1 )) i
          for (( i = cursor; i >= 1; i-- )); do
            if (( ZTUI_TREE_VIS_DEPTH[$i] == target_depth )); then
              zobj_set $id cursor $(( i - 1 ))
              break
            fi
          done
        fi
      fi
      ZOBJ_RESULT=none
      ;;
    enter)
      if (( n > 0 )); then
        ZOBJ_RESULT="select:${ZTUI_TREE_VIS_LABEL[$(( cursor + 1 ))]}"
      else
        ZOBJ_RESULT=none
      fi
      ;;
    a)
      TreeViewWidget_add $id "$(zobj_get $id new_node_label)"
      ZOBJ_RESULT=none
      ;;
    d)
      TreeViewWidget_remove $id
      ZOBJ_RESULT=none
      ;;
    r)
      local newlabel=$(zobj_get $id rename_label)
      if [[ -n $newlabel ]]; then
        TreeViewWidget_rename $id "$newlabel"
        zobj_set $id rename_label ""
      else
        zobj_set $id error "rename_label is empty"
      fi
      ZOBJ_RESULT=none
      ;;
    n)
      TreeViewWidget_nest $id
      ZOBJ_RESULT=none
      ;;
    u)
      TreeViewWidget_unnest $id
      ZOBJ_RESULT=none
      ;;
    esc)
      ZOBJ_RESULT=cancel
      ;;
    *)
      ZOBJ_RESULT=none
      ;;
  esac
  return 0
}

TreeViewWidget_destructor() {
  emulate -L zsh
  setopt localoptions
  return 0
}
