extern "C" {
#include "ContinuousSubgraphMatching.h"
}

#include "../ContinuousSubgraphMatching/graph/graph.h"
#include "../ContinuousSubgraphMatching/matching/graphflow.h"

struct graphflow_instance {
  Graphflow *inner;
  Graph *query_graph;
};

extern "C" GraphflowInstance *graphflow_new(void) {
  GraphflowInstance *graphflow = new graphflow_instance;
  graphflow->query_graph = new Graph();
  return graphflow;
}

extern "C" void add_query_edge(GraphflowInstance *graphflow,
                               unsigned int left_vertex,
                               unsigned int right_vertex, unsigned int label) {
  graphflow->query_graph->AddEdge(left_vertex, right_vertex, label);
}

// important: add vertices before edges
extern "C" void add_query_vertex(GraphflowInstance *graphflow, unsigned int id,
                                 unsigned int label) {
  graphflow->query_graph->AddVertex(id, label);
}

extern "C" void init_query(GraphflowInstance *graphflow) {
  Graph *initial_data = new Graph();
  graphflow->inner = new Graphflow(*graphflow->query_graph, *initial_data,
                                   100, false, false, false);
  graphflow->inner->Preprocessing();
  graphflow->inner->InitialMatching();
}

extern "C" void add_edge(GraphflowInstance *graphflow, unsigned int left_vertex,
                         unsigned int right_vertex, unsigned int label) {
  graphflow->inner->AddEdge(left_vertex, right_vertex, label);
}

extern "C" void add_vertex(GraphflowInstance *graphflow, unsigned int id,
                           unsigned int label) {
  graphflow->inner->AddVertex(id, label);
}

extern "C" void remove_edge(GraphflowInstance *graphflow,
                            unsigned int left_vertex, unsigned int right_vertex,
                            unsigned int label) {
  graphflow->inner->RemoveEdge(left_vertex, right_vertex);
}

extern "C" void remove_vertex(GraphflowInstance *graphflow, unsigned int id) {
  graphflow->inner->RemoveVertex(id);
}

extern "C" unsigned int find_matches(GraphflowInstance *graphflow,
                                     unsigned int order_index,
                                     unsigned int depth);

extern "C" unsigned long get_num_positive_results(GraphflowInstance *graphflow) {
    unsigned long count = 0;
    graphflow->inner->GetNumPositiveResults(count);    
    return count;
}

extern "C" unsigned long get_num_negative_results(GraphflowInstance *graphflow) {
    unsigned long count = 0;
    graphflow->inner->GetNumNegativeResults(count);    
    return count;
}

 extern "C" struct MatchPopResult pop_matches(GraphflowInstance* graphflow) {
    if (!graphflow->inner->matches.empty()) {
        Match match = graphflow->inner->matches[0];
        graphflow->inner->matches.erase(graphflow->inner->matches.begin());
        unsigned int* match_array = (unsigned int*) malloc(sizeof(unsigned int) * match.items.size()); 
        for (auto i = 0; i < match.items.size(); i++) {
            match_array[i] = match.items[i];
        }
        struct MatchPopResult match_pop_result = { match_array, match.items.size(), match.add, false };
        return match_pop_result;
    } else {
        struct MatchPopResult match_pop_result = { nullptr, 0, true, true };
        return match_pop_result;
    }
 }

 extern "C" void clear_matches(GraphflowInstance* graphflow) {
     graphflow->inner->matches.clear();
} 
