#!/bin/bash
# builds the tools
cd "$(dirname "$0")"; g++ -O3 -march=native -std=c++17 -o sim sim.cpp & g++ -O3 -march=native -std=c++17 -pthread -o deep deep.cpp & g++ -O3 -march=native -std=c++17 -pthread -o tune tune.cpp & g++ -O3 -march=native -std=c++17 -pthread -o feel feel.cpp & wait
