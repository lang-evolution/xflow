# SPC-query_scenarios
partof: REQ-purpose
###

# Change Scenarios

## 

Rule:

```
CommentForm(session, post_id, id, body) :-
    CommentId(@session: Session, @post_id: Id, @id: Id),
    CommentBody(@session: Session, @post_id: Id, body: String). 
```

Prev Data:

```
```
