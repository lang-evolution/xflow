extern "C" {
#include "ContinuousSubgraphMatching.h"
}

struct graphflow_instance {
    int a;
};

extern "C" GraphflowInstance *graphflow_new(void) {
    GraphflowInstance* graphflow = new graphflow_instance; 
    graphflow->a= 1234;
    return graphflow;
}

extern "C" int graphflow_inner(GraphflowInstance* gi) {
    return gi->a;
}
