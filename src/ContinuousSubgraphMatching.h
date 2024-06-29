#ifndef ContinousSubgraphMatching_h_INCLUDED
#define ContinousSubgraphMatching_h_INCLUDED

typedef struct graphflow_instance GraphflowInstance;

GraphflowInstance* graphflow_new(void);

int graphflow_inner(GraphflowInstance* gi);

#endif // ContinousSubgraphMatching_h_INCLUDED
