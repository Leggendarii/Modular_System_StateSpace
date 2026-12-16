function SYS = connect_elements_from_netlist(netlistFile)
%CONNECT_ELEMENTS_FROM_NETLIST Assign I/O names, create KCL blocks and connect.
% OP/elements must already have been built with build_elements_from_netlist.
%
% One-line use:
%   SYS = connect_elements_from_netlist('netlist.csv');
%
% Supported categories: Converter, Line, Grid.
% RL elements generate a warning and are not connected.
%
% Current convention, matching the supplied manual example:
%   - At a line From terminal, connected converter/grid currents are positive.
%   - At a line To terminal, grid currents are positive and converter currents
%     are negative.

if nargin < 1 || strlength(string(netlistFile)) == 0
    netlistFile = 'netlist.csv';
end

T = readtable(netlistFile,'TextType','string','VariableNamingRule','preserve');
required = ["Category","ID","Parameter","From","To"];
if ~all(ismember(required,string(T.Properties.VariableNames)))
    error('The netlist must contain: %s.',strjoin(required,', '));
end
T.Category = strtrim(T.Category);
T.Parameter = strtrim(T.Parameter);
T.ID = double(T.ID);
T.From = double(T.From);
T.To = double(T.To);

converterIDs = unique(T.ID(strcmpi(T.Category,'Converter')),'stable');
lineIDs = unique(T.ID(strcmpi(T.Category,'Line')),'stable');
gridIDs = unique(T.ID(strcmpi(T.Category,'Grid')),'stable');
rlIDs = unique(T.ID(strcmpi(T.Category,'RL')),'stable');


% Determine the external electrical node of each element.
converterNode = containers.Map('KeyType','double','ValueType','double');
for id = converterIDs.'
    rows = T(strcmpi(T.Category,'Converter') & T.ID == id,:);
    pv = rows(strcmpi(rows.Parameter,'PV'),:);
    branch = rows(strcmpi(rows.Parameter,'R_vsc2'),:);
    if isempty(pv) || isempty(branch)
        error('Converter %d requires PV and R_vsc2 rows.',id);
    end
    internalNode = nonzeroNode(pv.From(1),pv.To(1));
    converterNode(id) = oppositeNode(branch.From(1),branch.To(1),internalNode);
end

lineFrom = containers.Map('KeyType','double','ValueType','double');
lineTo = containers.Map('KeyType','double','ValueType','double');
for id = lineIDs.'
    rows = T(strcmpi(T.Category,'Line') & T.ID == id,:);
    branch = rows(strcmpi(rows.Parameter,'R_line'),:);
    if isempty(branch)
        error('Line %d requires an R_line row.',id);
    end
    lineFrom(id) = branch.From(1);
    lineTo(id) = branch.To(1);
end

rlFrom = containers.Map('KeyType','double','ValueType','double');
rlTo   = containers.Map('KeyType','double','ValueType','double');

for id = rlIDs.'
    rows = T(strcmpi(T.Category,'RL') & T.ID==id,:);
    branch = rows(strcmpi(rows.Parameter,'RL'),:);
    if isempty(branch)
        branch = rows(1,:); 
    end
    rlFrom(id) = branch.From(1);
    rlTo(id)   = branch.To(1);
end

gridNode = containers.Map('KeyType','double','ValueType','double');
for id = gridIDs.'
    rows = T(strcmpi(T.Category,'Grid') & T.ID == id,:);
    slack = rows(strcmpi(rows.Parameter,'Slack'),:);
    branch = rows(strcmpi(rows.Parameter,'R_grid'),:);
    if isempty(slack)
        error('Grid %d requires a Slack row.',id);
    end
    slackNode = nonzeroNode(slack.From(1),slack.To(1));
    if isempty(branch)
        gridNode(id) = slackNode;
    else
        gridNode(id) = oppositeNode(branch.From(1),branch.To(1),slackNode);
    end
end

systems = {};
systemInputs = {};
systemOutputs = {};
producedVoltages = strings(0,1);

% Converters
for id = converterIDs.'
    variableName = sprintf('ss_conv_%d', id);
    if ~evalin('caller', sprintf("exist('%s','var')",variableName))
        error( 'Required variable %s does not exist in the caller workspace.', variableName);
    end
    model = evalin( 'caller', variableName);
    n = converterNode(id);
    model.InputName = {
        sprintf('Pref_%d',id)
        sprintf('Vdc_ref_%d',id)
        sprintf('Vpoc_ref_%d',id)
        sprintf('V_%d_d',n)
        sprintf('V_%d_q',n)
        };
    model.OutputName = {
        sprintf('Ic_%d_d',id)
        sprintf('Ic_%d_q',id)
        };

    assignin('caller',variableName, model);
    systems{end+1} = model; %#ok<AGROW>
    systemInputs = [systemInputs; model.InputName(1:3)]; %#ok<AGROW>
    systemOutputs = [systemOutputs; model.OutputName]; %#ok<AGROW>
end

% Lines
for id = lineIDs.'

    variableName = sprintf( ...
        'ss_line_%d', ...
        id);

    if ~evalin( ...
            'caller', ...
            sprintf("exist('%s','var')",variableName))

        error( ...
            'Required variable %s does not exist in the caller workspace.', ...
            variableName);
    end

    model = evalin( ...
        'caller', ...
        variableName);

    nFrom = lineFrom(id);
    nTo   = lineTo(id);

    model.InputName = {
        sprintf('I_line_%d_from_d',id)
        sprintf('I_line_%d_from_q',id)
        sprintf('I_line_%d_to_d',id)
        sprintf('I_line_%d_to_q',id)
        };

    model.OutputName = {
        sprintf('V_%d_d',nFrom)
        sprintf('V_%d_q',nFrom)
        sprintf('V_%d_d',nTo)
        sprintf('V_%d_q',nTo)
        };

    assignin( ...
        'caller', ...
        variableName, ...
        model);

    systems{end+1} = model; %#ok<AGROW>

    producedVoltages = [
        producedVoltages
        string(model.OutputName(:))
        ]; %#ok<AGROW>

    systemOutputs = [
        systemOutputs
        model.InputName
        model.OutputName
        ]; %#ok<AGROW>
end


% RL
for id = rlIDs.'
    variableName = sprintf('ss_rl_%d',id);
    if ~evalin('caller',sprintf("exist('%s','var')",variableName))
        error('Required variable %s does not exist in the caller workspace.',variableName);
    end
    model = evalin('caller',variableName);
    nFrom = rlFrom(id);
    nTo   = rlTo(id);
    model.InputName = {
        sprintf('V_%d_d',nFrom)
        sprintf('V_%d_q',nFrom)
        sprintf('V_%d_d',nTo)
        sprintf('V_%d_q',nTo)
    };
    model.OutputName = {
        sprintf('Ir_%d_d',id)
        sprintf('Ir_%d_q',id)
    };
    assignin('caller',variableName,model);
    systems{end+1}=model; %#ok<AGROW>
    systemOutputs=[systemOutputs;model.OutputName]; %#ok<AGROW>
end


% Grids
for id = gridIDs.'
    variableName = sprintf( ...
        'ss_grid_%d', ...
        id);
    if ~evalin( ...
            'caller', ...
            sprintf("exist('%s','var')",variableName))
        error( ...
            'Required variable %s does not exist in the caller workspace.', ...
            variableName);
    end
    model = evalin( ...
        'caller', ...
        variableName);

    n = gridNode(id);

    model.InputName = {
        sprintf('V0_%d_d',id)
        sprintf('V0_%d_q',id)
        sprintf('V_%d_d',n)
        sprintf('V_%d_q',n)
        };
    model.OutputName = {
        sprintf('Ig_%d_d',id)
        sprintf('Ig_%d_q',id)
        };
    assignin( ...
        'caller', ...
        variableName, ...
        model);
    systems{end+1} = model; %#ok<AGROW>
    systemInputs = [
        systemInputs
        model.InputName(1:2)
        ]; %#ok<AGROW>
    systemOutputs = [
        systemOutputs
        model.OutputName
        ]; %#ok<AGROW>
end

% Nodes not supplied by a Line are exposed as shared external voltage inputs.
usedNodes = unique([cell2mat(values(converterNode)),cell2mat(values(gridNode)),...
                    cell2mat(values(lineFrom)),cell2mat(values(lineTo)),...
                    cell2mat(values(rlFrom)), cell2mat(values(rlTo))]);
for n = usedNodes
    for axisName = ["d","q"]
        voltageName = sprintf('V_%d_%s',n,axisName);
        if ~any(producedVoltages == voltageName)
            systemInputs{end+1} = voltageName; %#ok<AGROW>
        end
    end
end

% One KCL equation per line terminal and dq axis.
% Convention: injection = current ENTERING the node.
%   Converter: +Ic   Grid: -Ig   RL from: -Ir   RL to: +Ir
%   Line from: I_from enters the line -> I_from = +sum(injections)
%   Line to  : I_to   exits the line  -> I_to   = -sum(injections)
kclBlocks = {};
for id = lineIDs.'
    endpointData = {lineFrom(id),'from',+1; lineTo(id),'to',-1};
    for e = 1:2
        n    = endpointData{e,1};
        side = endpointData{e,2};
        s    = endpointData{e,3};
        for axisName = ["d","q"]
            names = strings(0,1);
            sgn   = zeros(0,1);

            for cid = converterIDs.'
                if converterNode(cid)==n
                    names(end+1) = sprintf('Ic_%d_%s',cid,axisName); sgn(end+1) = +1;
                end
            end
            for gid = gridIDs.'
                if gridNode(gid)==n
                    names(end+1) = sprintf('Ig_%d_%s',gid,axisName); sgn(end+1) = -1;
                end
            end
            for rid = rlIDs.'
                if rlFrom(rid)==n
                    names(end+1) = sprintf('Ir_%d_%s',rid,axisName); sgn(end+1) = -1;
                end
                if rlTo(rid)==n
                    names(end+1) = sprintf('Ir_%d_%s',rid,axisName); sgn(end+1) = +1;
                end
            end

            if isempty(names)
                error('No current-producing element found at node %d for Line %d.',n,id);
            end

            sgn   = s*sgn;                       % flip everything on the 'to' side
            signs = repmat("+",size(sgn));
            signs(sgn<0) = "-";
            lhs = sprintf('I_line_%d_%s_%s',id,side,axisName);
            rhs = strjoin(signs + names,' ');
            block = sumblk(sprintf('%s = %s',lhs,rhs));

            blockName = sprintf('S_node_%d_line_%d_%s_%s',n,id,side,axisName);
            assignin('caller',blockName,block);
            kclBlocks{end+1} = block; %#ok<AGROW>
        end
    end
end

systems = [systems,kclBlocks];
systemInputs = unique(systemInputs,'stable');
systemOutputs = unique(systemOutputs,'stable');
assignin('caller','systemInputs',systemInputs);
assignin('caller','systemOutputs',systemOutputs);
SYS = connect(systems{:},systemInputs,systemOutputs);
assignin('caller','SYS',SYS);
end


function node = nonzeroNode(a,b)
if a ~= 0
    node = a;
elseif b ~= 0
    node = b;
else
    error('A component row cannot have both terminals equal to zero.');
end
end

function node = oppositeNode(a,b,knownNode)
if a == knownNode && b ~= knownNode
    node = b;
elseif b == knownNode && a ~= knownNode
    node = a;
else
    error('Cannot identify the external terminal opposite node %d.',knownNode);
end
end
