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

plots = false;          % 1 if plots are wanted
f_analysis_max = 1e3;   % max range of frequency of study
tic

%% Decide what converter tuning to modify and by how much
factors = [1 0.9 0.8 0.7 0.6 ];
convID = "3";  

nCases     = numel(factors);
lambdaAll  = cell(nCases,1);
lambdaCrit = zeros(nCases,1);

%% Loading Parameters and OP in struct from datasheet and powerflows

% Plot schematic for verification
[G, components] = netlist_to_diagram('netlist1.csv','netlist_diagram.svg');

for i = 1:nCases
    
    %%%%%%%%%%%%%%%%%%%%%%%%%% Update tuning %%%%%%%%%%%%%%%%%%%%%%%%%%
    f = factors(i);                                                   %
                                                                      %
    scale.current = 1;                                                %
    scale.power   = f;                                                %
    scale.voltage = 1;                                                %
    scale.pll     = f;                                                %
                                                                      %
    outfile = sprintf('netlist_parameters_changed.csv');              %
    update_tunings('netlist1_parameters.csv',outfile, convID, scale); %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    
    %Static parameters
    parameters = loadParameters('netlist_parameters_changed.csv');
    netlist = loadNetlist('netlist1.csv');
    elements = unique(netlist(:,{'Category','ID'}),'rows','stable');

    startup
    OP = PF_results(powerflow(parameters,netlist), parameters, netlist);

    %% Building of single state spaces and connection
    build_elements_from_netlist('netlist1.csv');
    SYS1 = connect_elements_from_netlist('netlist1.csv');

    %% Stab analysis
    [lambdaAll{i}, lambdaCrit(i)]  = stability_analysis(SYS1, plots, f_analysis_max );
end

%% Plot evolution of poles in complex plane
plot_pole_evolution(lambdaAll, factors, 'Current scale', 1e3, lambdaCrit);