# Beta 38.3 group moves

Build 62 adds **Move into group** and **Move out of group** to layer actions. Moving out places the layer directly above its parent. A drag onto a group in another branch moves the layer into that group. Dragging between siblings still reorders them. A move into a group places the layer above its existing children.

Layer data and local transforms travel with the layer. The new parent can change its appearance through inherited effects and transforms. Cross-parent moves that change a clipping base or would create a cycle are rejected. Move a whole group to carry its internal clipping chain intact.

## iPad acceptance

1. Move editable vector ink and a nested group between groups. Check order, collapse state, drawing on the moved layer, undo and redo, then save and reopen.
2. Drag an item onto a group in another branch. Verify same-parent reordering still works and test a move out of a nested group.
3. Try to move a clipping base or clipped layer on its own. Confirm the move is rejected and the drawing is unchanged.
4. Move a group into a group with a transform, mask or blend mode. Check the settled preview and PNG/PDF output.

Regression cases were added to the domain harness. This environment has no Swift compiler or iPadOS SDK, so the harness, native build and device acceptance remain pending.
