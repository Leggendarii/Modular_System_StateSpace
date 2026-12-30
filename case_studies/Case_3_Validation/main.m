%% CASE STUDY 3: 2 OWPP + Onshore STATCOM

% Converter(1) : Aggregated OWPP converter (PV operation)
% Converter(3) : Aggregated OWPP converter (PV operation)
% Line(1)      : Equivalent transmission line
% Line(2)      : Equivalent transmission line
% RL(1)        : RL to connect elements terminating with shunt capacitors
% Grid(1)      : External AC grid equivalent
% Converter(2) : STATCOM connected at the onshore PCC
%
% Topology:
%
% OWPP Converter3 ---- Line ---- 
%                               |
%                              RL
%                               |
% OWPP Converter1 ---- Line ---- PCC ---- Grid
%                               |
%                            STATCOM
%

%% Clear all
close all
clear all
clc

plots = false;
tic

%% Loading Parameters and OP in struct from datasheet and powerflows

%Static parameters
parameters = loadParameters('netlist1_parameters.csv');
netlist = loadNetlist('netlist1.csv');
elements = unique(netlist(:,{'Category','ID'}),'rows','stable');

[G, components] = netlist_to_diagram('netlist1.csv','netlist_diagram.svg');

startup
OP = PF_results(powerflow(parameters,netlist), parameters, netlist);

%% Building of single state spaces and connection
build_elements_from_netlist('netlist1.csv');
SYS1 = connect_elements_from_netlist('netlist1.csv');

%% Stab analysis
[lambda, lambda_crit] = stability_analysis(SYS1, plots);

%% Validation Matlab vs PF
run("PF2Matlab.m")
