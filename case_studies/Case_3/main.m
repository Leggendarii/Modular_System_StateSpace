%% CASE STUDY 1: OWPP + Onshore STATCOM

% Converter(1) : Aggregated OWPP converter (PV operation)
% Line(1)      : Equivalent transmission line
% Grid(1)      : External AC grid equivalent
% Converter(2) : STATCOM connected at the onshore PCC
%
% Topology:
%
% OWPP Converter3 ---- Line ---- 
%                               |
% OWPP Converter1 ---- Line ---- PCC ---- Grid
%                               |
%                            STATCOM
%

%% Clear all
close all
clear all
clc
plots = 0; % 1 if plots are wanted
tic
%% Loading Parameters and OP in struct from datasheet and powerflows

factors = [1 0.9 0.8 0.7 0.6 ];
convID = "3";

nCases     = numel(factors);
lambdaAll  = cell(nCases,1);
lambdaCrit = zeros(nCases,1);
%%
for i = 1:nCases
    f = factors(i);

    scale.current = 1;
    scale.power   = f;
    scale.voltage = 1;
    scale.pll     = f;

    outfile = sprintf('netlist_parameters_changed.csv');

    update_tunings('netlist1_parameters.csv',outfile, convID, scale);

    %Static parameters
    parameters = loadParameters('netlist_parameters_changed.csv');
    netlist = loadNetlist('netlist1.csv');
    elements = unique( ...
        netlist(:,{'Category','ID'}), ...
        'rows', ...
        'stable');

    [G, components] = netlist_to_diagram( ...
        'netlist1.csv', ...
        'netlist_diagram.svg');

    startup
    OP = PF_results(powerflow(parameters,netlist), parameters, netlist);
%%
    build_elements_from_netlist('netlist1.csv');
    SYS1 = connect_elements_from_netlist('netlist1.csv');
    
    %% Stab analysis
    [lambdaAll{i}, lambdaCrit(i)]  = stability_analysis(SYS1, plots);
end
%%
plot_pole_evolution(lambdaAll, factors, 'Current scale', 1e3, lambdaCrit);