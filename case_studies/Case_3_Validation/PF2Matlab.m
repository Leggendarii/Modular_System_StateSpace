%% ======================= INPUTS =======================
% SYS (with A, B and StateName) must already be in the workspace

csvFile  = 'StatesPF_StepWT1.csv';    % PF export with the states of the 3 converters
inputIdx = 1;                         % 1 for Pref1, 4 for Pref2, 7 for Pref3

% Values the PF states are DIVIDED by (one column per converter)
% Use the decimal POINT: in MATLAB a comma starts a new element
%                _1                  _2                  _3
div_xpCctrl = [ 542.14755365267     542.20239428552     195     ];  % ki of power P
div_xqCctrl = [ 92.475              99.9                81.9                ];  % ki of power Q
div_xdPctrl = [ 2434.6669396687     2237.8781163049     2733.9974924232     ];  % ki of current d axis
div_xqPctrl = [ 2434.6669396687     2237.8781163049     2733.9974924232     ];  % ki of current q axis
div_x_phi   = [ 7895.6835208715     7895.6835208715     2842     ];  % ki of PLL
div_xPI     = [ 1                   1                   1                   ];  % PLL angle (no scaling)
div_Energy  = [ 0.03149             0.03149             0.03149             ];  % value in pu of DC link
div_LL      = [ 1/2.2505598141817   1/2.2505598141817   1/2.2505598141817   ];  % 1/T2 of the lead-lag

% Step
stepAmp  = 0.01;                      % step amplitude
tevent   = 5;                         % step time [s]

% Simulation and plot
tEnd  = 6;                            % [s]
Ts    = 1e-4;                         % [s]
fnom  = 50;                           % [Hz]
tZoom = [4.99 6];                  % x-axis limits [s]
%% ===================== END INPUTS =====================


%% State mapping
% {name, PF variable in the csv, MATLAB state name, divisors}
% Note: xPI / x_phi are crossed on purpose, as in the original script
map = { ...
    'xpCctrl', 'xpctrl', 'VSC.Flux_Vdc',     div_xpCctrl; ...
    'xqCctrl', 'xqctrl', 'VSC.Flux_Vc',      div_xqCctrl; ...
    'xdPctrl', 'xd',     'VSC.Q_d',          div_xdPctrl; ...
    'xqPctrl', 'xq',     'VSC.Q_q',          div_xqPctrl; ...
    'x_phi',   'xPI',    'VSC.Flux_PLL',     div_x_phi;   ...
    'xPI',     'x_phi',  'VSC.Theta',        div_xPI;     ...
    'Energy',  'Energy', 'VSC.Vdc',          div_Energy;  ...
    'LL',      'LL',     'VSC.Flux_laglead', div_LL};
nWT = 3;
nS  = size(map,1);

% Check the inputs
for k = 1:nS
    if numel(map{k,4}) ~= nWT
        error('div_%s has %d values instead of %d: decimal comma instead of point?', ...
              map{k,1}, numel(map{k,4}), nWT);
    end
end

% Find the MATLAB states by name (e.g. VSC.Flux_Vdc_1)
idx = zeros(nS,nWT);
for k = 1:nS
    for w = 1:nWT
        j = find(strcmp(SYS.StateName,sprintf('%s_%d',map{k,3},w)));
        if numel(j) ~= 1
            error('State "%s_%d" found %d times in SYS.StateName (expected 1).', ...
                  map{k,3}, w, numel(j));
        end
        idx(k,w) = j;
    end
end

%% Read PF export
clear T PF M
tic
T = readcell(csvFile,'Delimiter',',');
toc

obj  = strtrim(T(1,:));
var  = strtrim(T(2,:));
data = cell2mat(T(3:end,:));
PF.time = data(:,1);

if numel(unique(PF.time)) < 0.9*numel(PF.time)
    warning(['Many repeated time values: the csv has too few digits. ' ...
             'Export it again from PF and do not save it from Excel.']);
end

%% Assign the PF columns using the suffix _1 _2 _3 of the object name
for k = 1:nS
    for w = 1:nWT
        isObj = ~cellfun(@isempty,regexp(obj,sprintf('_%d$',w),'once'));
        col = find(isObj & strcmp(var,map{k,2}));
        if numel(col) ~= 1
            error('Variable "%s" of converter _%d found %d times in %s (expected 1).', ...
                  map{k,2}, w, numel(col), csvFile);
        end
        PF.(sprintf('%s_%d',map{k,1},w)) = data(:,col);
    end
end

%% Simulate the linear model
t  = (0:Ts:tEnd)';
nx = size(SYS.A,1);
nu = size(SYS.B,2);

u = zeros(length(t),nu);
u(t >= tevent,inputIdx) = stepAmp;

SYS1 = ss(SYS.A, SYS.B, eye(nx), zeros(nx,nu));
[y,t,~] = lsim(SYS1,u,t);             % NO equilibrium point added

%% PF deviations: remove the angle ramp (Theta only) and the initial value
idx0 = find(PF.time < tevent,1,'last');
dPF = cell(nS,nWT);
for k = 1:nS
    for w = 1:nWT
        v = PF.(sprintf('%s_%d',map{k,1},w));
        if strcmp(map{k,1},'xPI')
            v = v - 2*pi*fnom*PF.time;
        end
        dPF{k,w} = v - v(idx0);
    end
end

%% Check of the divisors (only printed, nothing is changed)
% shape: 1 = PF and MATLAB have the same shape, 0 = unrelated
% ideal div: divisor that would make the two curves overlap best
win = t >= tevent & t <= tZoom(2);
[tp,iu] = unique(PF.time);
for w = 1:nWT
    fprintf('\nConverter %d\n%-9s | %-18s | %5s | %6s | %12s | %12s\n', w, ...
            'PF state','MATLAB state','index','shape','your div','ideal div');
    for k = 1:nS
        p = interp1(tp,dPF{k,w}(iu),t(win));
        m = y(win,idx(k,w));
        fprintf('%-9s | %-18s | %5d | %6.3f | %12.5g | %12.5g\n', map{k,1}, ...
                sprintf('%s_%d',map{k,3},w), idx(k,w), ...
                (p'*m)/(norm(p)*norm(m)), map{k,4}(w), (p'*m)/(m'*m));
    end
end

%% Plot comparison: one figure per converter
for w = 1:nWT
    figure('Name',sprintf('PF vs MATLAB States - converter %d - %s',w,csvFile),'Color','w');
    tiledlayout(4,2,'TileSpacing','compact','Padding','compact');

    for k = 1:nS
        name = sprintf('%s_%d',map{k,1},w);
        M.(name) = y(:,idx(k,w));

        nexttile
        plot(PF.time, dPF{k,w}/map{k,4}(w), 'b', 'LineWidth',1.2)
        hold on
        plot(t, M.(name), 'r--', 'LineWidth',1.5)
        xline(tevent,'k--','HandleVisibility','off')
        grid on
        title(sprintf('%s  <->  %s_%d',name,map{k,3},w),'Interpreter','none')
        xlabel('Time [s]')
        ylabel('State')
        legend('PF','MATLAB','Location','best')
        xlim(tZoom)
    end
end