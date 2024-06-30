#ifndef ContinousSubgraphMatching_h_INCLUDED
#define ContinousSubgraphMatching_h_INCLUDED

#include <stdbool.h>

typedef struct graphflow_instance GraphflowInstance;

GraphflowInstance* graphflow_new(void);

void add_query_edge(GraphflowInstance* graphflow, unsigned int left_vertex, unsigned int right_vertex, unsigned int label);
void add_query_vertex(GraphflowInstance* graphflow, unsigned int id, unsigned int label);

void init_query(GraphflowInstance* graphflow);

void add_edge(GraphflowInstance* graphflow, unsigned int left_vertex, unsigned int right_vertex, unsigned int label);
void add_vertex(GraphflowInstance* graphflow, unsigned int id, unsigned int label);
void remove_edge(GraphflowInstance* graphflow, unsigned int left_vertex, unsigned int right_vertex, unsigned int label);
void remove_vertex(GraphflowInstance* graphflow, unsigned int label);

unsigned int find_matches(GraphflowInstance* graphflow, unsigned int order_index, unsigned int depth);

unsigned long get_num_positive_results(GraphflowInstance *graphflow);
unsigned long get_num_negative_results(GraphflowInstance *graphflow);

struct MatchPopResult {
    unsigned int* match_array;    
    unsigned long match_array_size;    
    bool add;
    bool empty;
};

struct MatchPopResult pop_matches(GraphflowInstance* graphflow);

void clear_matches(GraphflowInstance* graphflow);

#endif // ContinousSubgraphMatching_h_INCLUDED
