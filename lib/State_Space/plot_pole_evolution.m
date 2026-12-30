function L = plot_pole_evolution(lambdaAll, caseValues, caseLabel, fMax, lambdaCrit)
%PLOT_POLE_EVOLUTION Plot how the eigenvalues move across several cases.
%
%   L = plot_pole_evolution(lambdaAll, caseValues)
%   L = plot_pole_evolution(lambdaAll, caseValues, caseLabel, fMax, lambdaCrit)
%
%   lambdaAll  : cell array, one eigenvalue vector per case
%   caseValues : numeric vector with the swept parameter (e.g. factors)
%   caseLabel  : legend label for the parameter (default 'Case')
%   fMax       : only modes below this frequency [Hz] are plotted (default 1e3)
%   lambdaCrit : optional vector with the critical eigenvalue of each case
%
%   L          : nModes x nCases matrix of tracked eigenvalues
%                (row m = same mode followed across the cases), [] if the
%                number of states changes between cases.
%
%   Modes are tracked from one case to the next by minimum-cost matching
%   (matchpairs) on the relative distance between eigenvalues.

if nargin < 3 || isempty(caseLabel), caseLabel = 'Case'; end
if nargin < 4 || isempty(fMax),      fMax = 1e3;          end
if nargin < 5,                       lambdaCrit = [];     end

nCases = numel(lambdaAll);
nModes = numel(lambdaAll{1});
sameSize = all(cellfun(@numel, lambdaAll) == nModes);

%% ---------------- Mode tracking ----------------
if sameSize
    L = zeros(nModes, nCases);
    L(:,1) = lambdaAll{1}(:);
    for i = 2:nCases
        prev = L(:,i-1);
        curr = lambdaAll{i}(:);
        % relative distance: avoids mixing small poles with large ones
        C = abs(prev - curr.') ./ (abs(prev) + 1);
        M = matchpairs(C, 1e6);           % forces a full one-to-one match
        perm = zeros(nModes,1);
        perm(M(:,1)) = M(:,2);
        L(:,i) = curr(perm);
    end
else
    warning(['Number of eigenvalues changes across cases: ', ...
             'trajectories are not drawn, only the poles.']);
    L = [];
end

minReal = min(real(lambdaCrit));
maxReal = max(real(lambdaCrit));
minImag = min(imag(lambdaCrit));
maxImag = max(imag(lambdaCrit));

if maxReal < 0
    maxReal = 0;
end

maxAbsImag = max(abs(imag(lambdaCrit)))/(2*pi);

xlims = [minReal*1.1, maxReal*1.1];
ylims = [-maxAbsImag*1.1, maxAbsImag*1.1];

%% ---------------- Plot ----------------
cmap = turbo(nCases);
figure('Name','Pole evolution','NumberTitle','off');
hold on; grid on; box on;

% Trajectories (grey lines connecting the same mode)
if sameSize
    keep = any(abs(imag(L))/(2*pi) < fMax, 2);
    for m = find(keep).'
        plot(real(L(m,:)), imag(L(m,:))/(2*pi), '-', ...
            'Color', [0.65 0.65 0.65], 'HandleVisibility', 'off');
    end
end

% Poles of each case, coloured by case
for i = 1:nCases
    lam = lambdaAll{i}(:);
    lam = lam(abs(imag(lam))/(2*pi) < fMax);
    scatter(real(lam), imag(lam)/(2*pi), 40, cmap(i,:), 'x', 'LineWidth', 1.5, ...
        'DisplayName', sprintf('%s = %g', caseLabel, caseValues(i)));
end


xline(0, 'k--', 'HandleVisibility', 'off');
xlabel('Real part [1/s]');
ylabel('Imag part [Hz]');
title(sprintf('Pole evolution (|f| < %g Hz)', fMax));
legend('Location', 'bestoutside');
xlim(xlims)
ylim(ylims)

zetas = [0.20 0.10 0.05 0.01];

xl = xlims;
x = linspace(xl(1),0,1000);

for z = zetas

    k = sqrt(1/z^2 - 1)/(2*pi);
    f = abs(x)*k;

    plot(x, f ,':k','LineWidth',0.1,'HandleVisibility','off')
    plot(x,-f ,':k','LineWidth',0.1,'HandleVisibility','off')

    % label position
    xt = 0.15*xl(1);
    ft = abs(xt)*k;

    % Angolo della linea sullo schermo
    ang = rad2deg(atan(k));

    text(xt, ft, sprintf('%g%%',100*z), ...
        'Rotation',ang,...
        'HorizontalAlignment','center',...
        'BackgroundColor','w',...
        'Margin',1,...
        'Clipping','on');
end

grid off
end