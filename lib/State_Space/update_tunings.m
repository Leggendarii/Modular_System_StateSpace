function update_tunings(csv_in,csv_out,convID, scale)

% Example:
%
% scale.current = 2;      % 2x faster
% scale.power   = 1.5;    % 50% faster
% scale.voltage = 1;
% scale.pll     = 0.5;    % 2x slower
%
% update_tunings('tunings.csv','tunings_new.csv',scale)

T = readtable(csv_in,'Delimiter',',');

% Ensure text columns are strings
T.Category  = string(T.Category);
T.ID  = string(T.ID);

T.Parameter = string(T.Parameter);

%% Mapping

loops.current = { ...
    'Kp_inner_d','Ki_inner_d',...
    'Kp_inner_q','Ki_inner_q'};

loops.power = { ...
    'Kp_outer_P','Ki_outer_P'};

loops.voltage = { ...
    'Kp_outer_V','Ki_outer_V'};

loops.pll = { ...
    'Kp_pll','Ki_pll'};

%% Apply scaling

fields = fieldnames(scale);

for f = 1:length(fields)

    loopname = fields{f};
    fac = scale.(loopname);

    params = loops.(loopname);

    for k = 1:length(params)

        pname = params{k};

        idx = T.Category=="Converter"  & T.ID == convID &...
              T.Parameter==pname;

        if startsWith(pname,'Kp')
            T.Value(idx) = T.Value(idx)*fac;
        elseif startsWith(pname,'Ki')
            T.Value(idx) = T.Value(idx)*fac^2;
        end

    end

end

%% Save

writetable(T,csv_out);

fprintf('Written %s\n',csv_out);

end