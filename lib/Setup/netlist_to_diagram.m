function [G, components] = netlist_to_diagram(csvFile, outputFile)
%NETLIST_TO_DIAGRAM Draw a non-simulatable electrical diagram from a CSV netlist.
%   [G, COMPONENTS] = NETLIST_TO_DIAGRAM(CSVFILE) reads the netlist,
%   collapses parameter rows into named components, and draws the topology.
%
%   NETLIST_TO_DIAGRAM(CSVFILE, OUTPUTFILE) also exports the figure. SVG is
%   recommended, for example: netlist_to_diagram('netlist.csv','diagram.svg')
%
% Expected columns: Category, ID, Parameter, From, To
% Node 0 is treated as electrical ground/reference and is not drawn as a bus.

if nargin < 1 || strlength(string(csvFile)) == 0
    csvFile = 'netlist.csv';
end
if nargin < 2
    outputFile = '';
end

T = readtable(csvFile, 'TextType', 'string', 'VariableNamingRule', 'preserve');
required = ["Category","ID","Parameter","From","To"];
if ~all(ismember(required, string(T.Properties.VariableNames)))
    error('The CSV must contain: Category, ID, Parameter, From, To.');
end
T = T(~ismissing(T.Category) & strlength(strtrim(T.Category)) > 0, :);
T.Category = strtrim(T.Category);
T.Parameter = strtrim(T.Parameter);
T.ID = double(T.ID);
T.From = double(T.From);
T.To = double(T.To);

keys = unique(T(:, {'Category','ID'}), 'rows', 'stable');
components = struct('Name', {}, 'Type', {}, 'From', {}, 'To', {});

for k = 1:height(keys)
    category = keys.Category(k);
    id = keys.ID(k);
    rows = T(T.Category == category & T.ID == id, :);
    params = rows.Parameter;

    switch lower(category)
        case "converter"
            pv = rows(contains(lower(params), "pv"), :);
            if ~isempty(pv)
                acNode = nonzeroNode(pv.From(1), pv.To(1));
                components(end+1) = makeComponent("Converter " + id, "Converter", NaN, acNode); %#ok<AGROW>
            end
            rl = rows(contains(lower(params), "r_") | contains(lower(params), "l_"), :);
            if ~isempty(rl)
                [a,b] = dominantPair(rl);
                components(end+1) = makeComponent("RL filter " + id, "Filter", a, b); %#ok<AGROW>
            end

        case "line"
            seriesRows = rows(contains(lower(params), "r_") | contains(lower(params), "l_"), :);
            if isempty(seriesRows)
                seriesRows = rows(rows.From ~= 0 & rows.To ~= 0, :);
            end
            if ~isempty(seriesRows)
                [a,b] = dominantPair(seriesRows);
                components(end+1) = makeComponent("Pi line " + id, "Line", a, b); %#ok<AGROW>
            end

        case "rl"
            [a,b] = dominantPair(rows);
            components(end+1) = makeComponent("RL branch " + id, "RL", a, b); %#ok<AGROW>

        case "grid"
            slack = rows(contains(lower(params), "slack"), :);
            if ~isempty(slack)
                gridNode = nonzeroNode(slack.From(1), slack.To(1));
                components(end+1) = makeComponent("Grid " + id, "Grid", NaN, gridNode); %#ok<AGROW>
            end
            zRows = rows(contains(lower(params), "r_") | contains(lower(params), "l_"), :);
            if ~isempty(zRows)
                [a,b] = dominantPair(zRows);
                components(end+1) = makeComponent("Grid impedance " + id, "GridZ", a, b); %#ok<AGROW>
            end

        otherwise
            nz = rows(rows.From ~= 0 & rows.To ~= 0, :);
            if ~isempty(nz)
                [a,b] = dominantPair(nz);
                components(end+1) = makeComponent(category + " " + id, "Other", a, b); %#ok<AGROW>
            end
    end
end

% Build a bipartite graph: bus nodes <-> component nodes.
allBusNumbers = [];
for k = 1:numel(components)
    if ~isnan(components(k).From) && components(k).From ~= 0
        allBusNumbers(end+1) = components(k).From; %#ok<AGROW>
    end
    if ~isnan(components(k).To) && components(k).To ~= 0
        allBusNumbers(end+1) = components(k).To; %#ok<AGROW>
    end
end
allBusNumbers = unique(allBusNumbers, 'stable');
busNames = "" + string(allBusNumbers);
componentNames = string({components.Name});
nodeNames = [busNames, componentNames];
nodeType = [repmat("", 1, numel(busNames)), string({components.Type})];

s = strings(0,1); t = strings(0,1);
for k = 1:numel(components)
    c = string(components(k).Name);
    if ~isnan(components(k).From) && components(k).From ~= 0
        s(end+1,1) = "" + components(k).From; t(end+1,1) = c; %#ok<AGROW>
    end
    if ~isnan(components(k).To) && components(k).To ~= 0
        s(end+1,1) = c; t(end+1,1) = "" + components(k).To; %#ok<AGROW>
    end
end
G = graph(s, t, [], cellstr(nodeNames));
G.Nodes.Type = nodeType(:);

figure('Color','w','Name','Netlist diagram');
p = plot(G, 'Layout','force', 'NodeLabel', G.Nodes.Name, ...
    'LineWidth',1.4, 'EdgeColor',[0.25 0.25 0.25], 'MarkerSize',8);
axis off
p.NodeFontSize = 10;
p.NodeColor = repmat([0.25 0.25 0.25], numnodes(G), 1);

styleNodes(p, G, "",       [0.25 0.25 0.25], 'o', 5);
styleNodes(p, G, "Converter", [0.85 0.33 0.10], 's', 10);
styleNodes(p, G, "Filter",    [0.85 0.33 0.10], 's', 10);
styleNodes(p, G, "Line",      [0.49 0.18 0.56], 's', 11);
styleNodes(p, G, "RL",        [0.25 0.25 0.25], 's', 10);
styleNodes(p, G, "Grid",      [0.00 0.45 0.74], 'o', 12);
styleNodes(p, G, "GridZ",     [0.00 0.45 0.74], 's', 10);
title('Electrical topology reconstructed from netlist', 'FontWeight','bold');

if strlength(string(outputFile)) > 0
    try
        exportgraphics(gcf, outputFile, 'ContentType','vector');
    catch
        saveas(gcf, outputFile);
    end
end
end

function c = makeComponent(name, type, fromNode, toNode)
c = struct('Name', char(name), 'Type', char(type), 'From', fromNode, 'To', toNode);
end

function node = nonzeroNode(a,b)
if a ~= 0
    node = a;
elseif b ~= 0
    node = b;
else
    node = NaN;
end
end

function [a,b] = dominantPair(rows)
pairs = sort([rows.From, rows.To], 2);
pairs = pairs(all(pairs ~= 0, 2), :);
if isempty(pairs)
    error('A component has no valid non-ground terminal pair.');
end
[u,~,group] = unique(pairs, 'rows', 'stable');
counts = accumarray(group, 1);
[~,idx] = max(counts);
a = u(idx,1); b = u(idx,2);
end

function styleNodes(p, G, type, color, marker, markerSize)
idx = find(G.Nodes.Type == type);
if ~isempty(idx)
    highlight(p, idx, 'NodeColor',color, 'Marker',marker, 'MarkerSize',markerSize);
end
end
