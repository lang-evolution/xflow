# SPC-query_scenarios
partof: REQ-purpose
###

# Change Scenarios

## Scenario 0 - Posts, Comments and Tags 

Rules:

```
# Post
PostForm(session, id, title) :-
    PostId(session: Session, id: Id),
    PostTitle(session: Session, id: Id, @title: String).
    
# Comments
CommentForm(session, post_id, id, body) :-
    CommentId(session: Session, post_id: Id, id: Id),
    CommentBody(session: Session, post_id: Id, @body: String).

# Tags
TagForm(session, post_id, id, value) :-
    TagId(session: Session, post_id: Id, id: Id),
    TagValue(session: Session, post_id: Id, @value: String).
```

For Loops:

```
for { session, id as post_id, title } in PostForm

    <div>Post Title: { title }</div>

    Comments:

    for { session, post_id = post_id, body } in CommentForm

        <div>Comment Body: { body }</div>


    Tags:
    
    for { session, post_id = post_id, value } in TagForm

        <div>Tag Value: { value }</div>
```

Delta 0

```
+PostId("session0", "postid0")
+PostTitle("session0", "postid0", "posttitle0")
```

Output 0

```
+PostForm("session0", "postid0", "posttitle0")
```

Delta 1

```
+CommentId("session0", "post
```
