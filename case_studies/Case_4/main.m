%% CASE STUDY 4: 4 OWPP + 3 Onshore STATCOM


%% Clear all
close all
clear all
clc

plots = false;
f_analysis_max = 1e3;

tic
%% Loading Parameters and OP in struct from datasheet and powerflows
%Static parameters
parameters = loadParameters('netlist1_parameters.csv');
netlist = loadNetlist('netlist1.csv');
elements = unique(netlist(:,{'Category','ID'}), 'rows', 'stable');
[G, components] = netlist_to_diagram('netlist1.csv','netlist_diagram.svg');

startup
OP = PF_results(powerflow(parameters,netlist), parameters, netlist);

%% Building of single state spaces and connection
build_elements_from_netlist('netlist1.csv');
SYS1 = connect_elements_from_netlist('netlist1.csv');

%% Stability analysis
[lambda, lambda_crit] = stability_analysis(SYS1, plots, f_analysis_max );
